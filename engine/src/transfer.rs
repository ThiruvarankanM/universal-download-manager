use crate::{model::*, store::Store};
use anyhow::{bail, ensure, Context, Result};
use reqwest::{
    blocking::{Client, Response},
    header::*,
};
use sha2::{Digest, Sha256};
use std::{
    fs::{File, OpenOptions},
    io::{Read, Seek, SeekFrom, Write},
    sync::{
        atomic::{AtomicBool, AtomicU64, Ordering::SeqCst},
        Arc, Mutex,
    },
    thread,
    time::{Duration, Instant},
};
// The shipping binary never reads this variable or exits at a checkpoint.
fn checkpoint(_name: &str) {
    #[cfg(feature = "crash-tests")]
    if std::env::var("UDM_CRASH_AT").as_deref() == Ok(_name) {
        std::process::exit(77);
    }
}
pub type Shared = Arc<Mutex<Job>>;
pub const BLOCK: u64 = 1024 * 1024;
#[derive(Default)]
pub struct Origin(std::sync::atomic::AtomicUsize);
struct Permit<'a>(&'a Origin);
impl Drop for Permit<'_> {
    fn drop(&mut self) {
        self.0 .0.fetch_sub(1, SeqCst);
    }
}
pub struct Run {
    pub origin: Arc<Origin>,
    pub active: std::sync::atomic::AtomicUsize,
    pub durable: AtomicU64,
    pub stop: AtomicBool,
    pub bytes: AtomicU64,
    pub job: Shared,
    pub store: Arc<Store>,
    pub client: Client,
    pub global: Arc<Limiter>,
    pub local: Limiter,
    pub streams: usize,
    pub retry: AtomicU64,
    pub seq: usize,
}
impl Run {
    fn permit(&self) -> Result<Permit<'_>> {
        loop {
            self.check()?;
            if self
                .origin
                .0
                .try_update(SeqCst, SeqCst, |n| (n < 8).then_some(n + 1))
                .is_ok()
            {
                return Ok(Permit(&self.origin));
            }
            thread::sleep(Duration::from_millis(25));
        }
    }
    fn check(&self) -> Result<()> {
        ensure!(!self.stop.load(SeqCst), "Paused");
        Ok(())
    }
    fn update(&self, f: impl FnOnce(&mut Job)) -> Result<()> {
        let mut j = self.job.lock().unwrap();
        f(&mut j);
        self.store.save(&j, self.seq)
    }
}
pub struct Limiter {
    pub rate: AtomicU64,
    next: Mutex<Instant>,
}
impl Limiter {
    pub fn new(rate: u64) -> Self {
        Self {
            rate: AtomicU64::new(rate),
            next: Mutex::new(Instant::now()),
        }
    }
    fn take(&self, n: usize, run: &Run) -> Result<()> {
        let rate = self.rate.load(SeqCst);
        if rate == 0 {
            return Ok(());
        }
        let due = {
            let mut next = self.next.lock().unwrap();
            let t = (*next).max(Instant::now());
            *next = t + Duration::from_secs_f64(n as f64 / rate as f64);
            t
        };
        while Instant::now() < due && self.rate.load(SeqCst) == rate {
            run.check()?;
            thread::sleep(
                due.saturating_duration_since(Instant::now())
                    .min(Duration::from_millis(40)),
            );
        }
        Ok(())
    }
    pub fn set(&self, rate: u64) {
        self.rate.store(rate, SeqCst);
        *self.next.lock().unwrap() = Instant::now();
    }
}
pub fn client() -> Result<Client> {
    Ok(Client::builder()
        .connect_timeout(Duration::from_secs(12))
        .timeout(Duration::from_secs(25))
        .user_agent(concat!(
            "UniversalDownloadManager/",
            env!("CARGO_PKG_VERSION")
        ))
        .redirect(reqwest::redirect::Policy::custom(|a| {
            if a.previous().len() >= 8
                || (a.url().scheme() == "http"
                    && a.previous().iter().any(|u| u.scheme() == "https"))
            {
                a.error("Unsafe or excessive redirects")
            } else {
                a.follow()
            }
        }))
        .build()?)
}
fn header(r: &Response, k: HeaderName) -> &str {
    r.headers()
        .get(k)
        .and_then(|h| h.to_str().ok())
        .unwrap_or("")
}
fn inspect(r: &Response, j: &Job) -> Result<()> {
    let encoding = header(r, CONTENT_ENCODING);
    ensure!(
        encoding.is_empty() || encoding.eq_ignore_ascii_case("identity"),
        "Server returned encoded bytes. Choose a direct link."
    );
    let ext = j
        .path
        .extension()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase();
    ensure!(
        !header(r, CONTENT_TYPE)
            .to_ascii_lowercase()
            .starts_with("text/html")
            || matches!(ext.as_str(), "htm" | "html"),
        "Received a web page. Check sign-in or replace the link."
    );
    Ok(())
}
fn strong(tag: &str) -> bool {
    tag.len() >= 2
        && tag.starts_with('"')
        && tag.ends_with('"')
        && !tag[1..tag.len() - 1].contains('"')
}
impl Run {
    fn request(&self, j: &Job, range: Option<(u64, u64)>) -> Result<Response> {
        self.check()?;
        let mut q = self.client.get(&j.url).header(ACCEPT_ENCODING, "identity");
        if let Some((a, b)) = range {
            q = q.header(RANGE, format!("bytes={}-{}", a, b - 1));
            if !j.tag.is_empty() {
                q = q.header(IF_RANGE, &j.tag);
            }
        }
        let r = q.send().map_err(|e| {
            if e.is_connect() || e.is_timeout() {
                self.retry.store(1, SeqCst);
            }
            anyhow::anyhow!("Cannot connect. Check network, TLS and proxy settings.")
        })?;
        match r.status().as_u16() {
            200 | 206 => {
                inspect(&r, j)?;
                self.job.lock().unwrap().protocol = format!("{:?}", r.version());
                Ok(r)
            }
            401 | 403 => bail!("Access expired or denied. Replace the link."),
            416 => bail!("File size or range changed. Restart with a new link."),
            code @ (408 | 429 | 500..=599) => {
                let text = header(&r, RETRY_AFTER);
                let seconds = text
                    .parse::<u64>()
                    .ok()
                    .or_else(|| {
                        httpdate::parse_http_date(text)
                            .ok()?
                            .duration_since(std::time::SystemTime::now())
                            .ok()
                            .map(|d| d.as_secs() + 1)
                    })
                    .unwrap_or(2);
                self.retry.fetch_max(seconds.clamp(1, 86400), SeqCst);
                bail!("HTTP {code} · Server temporarily unavailable")
            }
            code => bail!("HTTP {code} · Check the download link"),
        }
    }
}
impl Run {
    fn copy(&self, r: &mut impl Read, w: &mut File, max: Option<u64>) -> Result<(u64, Vec<u8>)> {
        let mut buf = [0; 32768];
        let mut n = 0;
        let mut h = Sha256::new();
        loop {
            self.check()?;
            let len = r.read(&mut buf).map_err(|_| {
                self.retry.store(2, SeqCst);
                anyhow::anyhow!("Transfer interrupted")
            })?;
            if len == 0 {
                break;
            }
            n += len as u64;
            ensure!(
                max.is_none_or(|m| n <= m),
                "Response exceeded expected length"
            );
            self.local.take(len, self)?;
            self.global.take(len, self)?;
            self.check()?;
            w.write_all(&buf[..len])
                .context("Cannot write. Check disk space and permissions.")?;
            h.update(&buf[..len]);
            self.bytes.fetch_add(len as u64, SeqCst);
        }
        ensure!(max.is_none_or(|m| n == m), "Response ended early");
        Ok((n, h.finalize().to_vec()))
    }
}
fn verified(file: &mut File, a: u64, b: u64, digest: &[u8]) -> Result<bool> {
    file.seek(SeekFrom::Start(a))?;
    let mut h = Sha256::new();
    let n = std::io::copy(&mut file.take(b - a), &mut h)?;
    Ok(n == b - a && h.finalize().as_slice() == digest)
}
fn end(a: u64, n: u64) -> u64 {
    (a + BLOCK).min(n)
}
impl Run {
    fn pending(&self, j: &Job, n: u64) -> Result<Vec<u64>> {
        let mut valid = std::collections::HashSet::new();
        let mut done = 0;
        let mut f = File::open(j.part())?;
        for (a, b, h) in self.store.pieces(&j.id)? {
            self.check()?;
            if a < n && a % BLOCK == 0 && b == end(a, n) && verified(&mut f, a, b, &h)? {
                valid.insert(a);
                done += b - a;
            }
        }
        self.bytes.store(done, SeqCst);
        self.durable.store(done, SeqCst);
        ensure!(n <= 16 * 1024_u64.pow(4), "File exceeds 16 TiB");
        Ok((0..n)
            .step_by(BLOCK as usize)
            .filter(|a| !valid.contains(a))
            .collect())
    }
}
impl Run {
    fn piece(&self, j: &Job, mut r: Response, a: u64, b: u64) -> Result<()> {
        ensure!(
            r.status() == 206
                && (!j.expected.is_empty()
                    || j.resource == hex::encode(Sha256::digest(r.url().as_str().as_bytes())))
                && strong(&j.tag)
                && header(&r, ETAG) == j.tag,
            "Source changed or ignored ranges. Restart separately."
        );
        ensure!(
            Some(check_range(header(&r, CONTENT_RANGE), a, b)?) == j.total,
            "Remote length changed"
        );
        j.check_folder()?;
        let mut w = OpenOptions::new().write(true).open(j.part())?;
        w.seek(SeekFrom::Start(a))?;
        let mut records = Vec::new();
        let mut offset = a;
        while offset < b {
            let stop = end(offset, b);
            let length = stop - offset;
            let (_, digest) = self.copy(&mut (&mut r).take(length), &mut w, Some(length))?;
            records.push((offset, stop, digest));
            offset = stop;
        }
        ensure!(
            r.read(&mut [0u8; 1])
                .map_err(|_| anyhow::anyhow!("Incomplete response"))?
                == 0,
            "Response exceeded expected length"
        );
        checkpoint("before-sync");
        w.sync_data()?;
        checkpoint("after-sync");
        self.store.record_batch(&j.id, &records)?;
        checkpoint("after-commit");
        self.durable.fetch_add(b - a, SeqCst);
        Ok(())
    }
}
impl Run {
    fn parallel(&self, j: &Job, n: u64) -> Result<()> {
        let work = self.pending(j, n)?;
        let next = Mutex::new(0usize);
        let group = AtomicBool::new(false);
        let errors = Mutex::new(None);
        let window = std::sync::atomic::AtomicUsize::new(1);
        let baseline = self.bytes.load(SeqCst);
        let sample = Mutex::new((Instant::now(), baseline, 0.0_f64));
        let indices: Vec<_> = (0..self.streams).collect();
        let max = self.streams.min(work.len());
        thread::scope(|s| {
            for index in &indices[..max] {
                s.spawn(|| {
                    while !self.stop.load(SeqCst) {
                        if *next.lock().unwrap() >= work.len() {
                            break;
                        }
                        if *index >= window.load(SeqCst) {
                            thread::sleep(Duration::from_millis(15));
                            continue;
                        }
                        let Some((a, b)) =
                            claim(&work, &mut next.lock().unwrap(), n, group.load(SeqCst))
                        else {
                            break;
                        };
                        let started = Instant::now();
                        let Ok(permit) = self.permit() else { break };
                        self.active.fetch_add(1, SeqCst);
                        let result = self
                            .request(j, Some((a, b)))
                            .and_then(|r| self.piece(j, r, a, b));
                        self.active.fetch_sub(1, SeqCst);
                        drop(permit);
                        if let Err(e) = result {
                            let mut err = errors.lock().unwrap();
                            if err.is_none() {
                                *err = Some(e);
                            }
                            self.stop.store(true, SeqCst);
                            break;
                        }
                        let rate = (b - a) as f64 / started.elapsed().as_secs_f64().max(0.001);
                        group.store(rate > 40.0 * BLOCK as f64, SeqCst);
                        let mut state = sample.lock().unwrap();
                        let elapsed = state.0.elapsed().as_secs_f64();
                        let current = window.load(SeqCst);
                        let bytes = self.bytes.load(SeqCst);
                        if elapsed >= 0.65 || (state.2 == 0.0 && bytes > baseline) {
                            let rate = (bytes - state.1) as f64 / elapsed.max(0.001);
                            let new = if state.2 == 0.0 || rate > state.2 * 1.10 {
                                (current * 2).min(max)
                            } else if rate < state.2 * 0.75 {
                                (current / 2).max(1)
                            } else {
                                current
                            };
                            window.store(new, SeqCst);
                            *state = (Instant::now(), bytes, rate);
                        }
                    }
                });
            }
        });
        if let Some(e) = errors.into_inner().unwrap() {
            return Err(e);
        }
        ensure!(self.bytes.load(SeqCst) == n, "Incomplete coverage");
        Ok(())
    }
}
// Only join consecutive missing blocks. Never span an already verified interval.
fn claim(work: &[u64], next: &mut usize, n: u64, fast: bool) -> Option<(u64, u64)> {
    let start = *work.get(*next)?;
    *next += 1;
    let mut stop = end(start, n);
    while fast
        && stop.is_multiple_of(BLOCK)
        && !stop.is_multiple_of(BLOCK * 8)
        && work.get(*next) == Some(&stop)
    {
        *next += 1;
        stop = end(stop, n);
    }
    Some((start, stop))
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn every_sparse_pattern_preserves_exact_coverage() {
        let n = 11 * BLOCK + 3;
        for mask in 0..4096 {
            let missing: Vec<_> = (0..12)
                .filter(|i| mask & (1 << i) != 0)
                .map(|i| i * BLOCK)
                .collect();
            let mut next = 0;
            let mut claimed = Vec::new();
            while let Some((a, b)) = claim(&missing, &mut next, n, true) {
                assert!(a < b && b <= n && b - a <= 8 * BLOCK);
                claimed.extend((a..b).step_by(BLOCK as usize));
            }
            assert_eq!(claimed, missing);
        }
    }
}
#[path = "download.rs"]
mod download;
