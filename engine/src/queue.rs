use crate::{model::*, store::Store, transfer::*};
use anyhow::{bail, ensure, Result};
use chrono::{Local, Timelike, Utc};
use serde_json::{json, Value};
use std::{
    path::Path,
    sync::{
        atomic::{AtomicBool, AtomicU64, Ordering::SeqCst},
        Arc, Mutex,
    },
    thread::{self, JoinHandle},
    time::Instant,
};
struct Worker {
    run: Arc<Run>,
    handle: JoinHandle<Result<()>>,
    last: u64,
    time: Instant,
    manual: Option<bool>,
}
pub struct Queue {
    store: Arc<Store>,
    jobs: Vec<Shared>,
    policy: Policy,
    workers: Vec<Worker>,
    client: reqwest::blocking::Client,
    limit: Arc<Limiter>,
    network_hold: bool,
    pub quitting: bool,
}
impl Queue {
    pub fn open(path: &Path) -> Result<Self> {
        let store = Arc::new(Store::open(path)?);
        let policy = store.policy()?;
        let jobs = store
            .load()?
            .into_iter()
            .map(|mut j| {
                if matches!(
                    j.state.as_str(),
                    "downloading" | "verifying" | "finalizing" | "pausing"
                ) {
                    j.status("queued", "Recovering");
                }
                Arc::new(Mutex::new(j))
            })
            .collect();
        Ok(Self {
            store,
            jobs,
            limit: Arc::new(Limiter::new(policy.limit)),
            policy,
            client: client()?,
            workers: vec![],
            network_hold: std::env::var_os("UDM_WAIT_FOR_NETWORK").is_some(),
            quitting: false,
        })
    }
}
impl Queue {
    pub fn add(&mut self, j: Job) -> Result<()> {
        for item in &self.jobs {
            let old = item.lock().unwrap();
            ensure!(
                old.path != j.path,
                "Name already in history. Choose a different name."
            );
            ensure!(
                old.url != j.url || matches!(old.state.as_str(), "complete" | "failed" | "paused"),
                "Link already in queue"
            );
        }
        self.store.save(&j, self.jobs.len())?;
        self.jobs.push(Arc::new(Mutex::new(j)));
        Ok(())
    }
    pub fn snapshot(&self) -> Value {
        let jobs = self
            .jobs
            .iter()
            .map(|a| serde_json::to_value(&*a.lock().unwrap()).unwrap())
            .collect::<Vec<_>>();
        json!({"keychain":self.store.keychain(),"jobs":jobs,"policy":self.policy,"allowed":self.allowed()})
    }
    fn allowed(&self) -> bool {
        !self.network_hold && self.policy.allows(Local::now().hour() as i32)
    }
    pub fn idle(&self) -> bool {
        self.workers.is_empty()
    }
}
impl Queue {
    fn launch(&mut self, i: usize) -> Result<()> {
        let job = self.jobs[i].clone();
        let cap = {
            let mut j = job.lock().unwrap();
            j.status("downloading", "Connecting");
            self.store.save(&j, i)?;
            j.cap
        };
        let host = job.lock().unwrap().host.clone();
        let origin = self
            .workers
            .iter()
            .find(|w| w.run.job.lock().unwrap().host == host)
            .map(|w| w.run.origin.clone())
            .unwrap_or_default();
        let run = Arc::new(Run {
            origin,
            active: Default::default(),
            durable: AtomicU64::new(0),
            job,
            store: self.store.clone(),
            stop: AtomicBool::new(false),
            bytes: AtomicU64::new(0),
            retry: AtomicU64::new(0),
            global: self.limit.clone(),
            local: Limiter::new(cap),
            streams: self.policy.streams,
            client: self.client.clone(),
            seq: i,
        });
        let r = run.clone();
        let handle = thread::spawn(move || r.execute());
        self.workers.push(Worker {
            run,
            handle,
            last: 0,
            time: Instant::now(),
            manual: None,
        });
        Ok(())
    }
}
impl Worker {
    fn pause(&mut self, manual: bool) {
        if self.manual != Some(true) {
            self.manual = Some(manual);
        }
        self.run.stop.store(true, SeqCst);
        self.run
            .job
            .lock()
            .unwrap()
            .status("pausing", "Finishing writes");
    }
    fn sample(&mut self) {
        let mut j = self.run.job.lock().unwrap();
        j.saved = self.run.durable.load(SeqCst);
        j.active = self.run.active.load(SeqCst);
        if j.state == "downloading" {
            let now = self.run.bytes.load(SeqCst);
            let elapsed = self.time.elapsed().as_secs_f64();
            j.done = now;
            if elapsed >= 0.6 {
                j.speed = (now.saturating_sub(self.last) as f64 / elapsed) as u64;
                self.time = Instant::now();
                self.last = now;
            }
        }
    }
}
impl Worker {
    fn finish(self) -> Result<()> {
        let result = self
            .handle
            .join()
            .unwrap_or_else(|_| Err(anyhow::anyhow!("Transfer stopped unexpectedly")));
        let mut j = self.run.job.lock().unwrap();
        j.active = 0;
        if result.is_err() {
            j.done = j.saved;
        }
        let retry = self.run.retry.load(SeqCst);
        match result {
            Ok(()) => {
                let label = if j.expected.is_empty() {
                    "Downloaded"
                } else {
                    "Verified"
                };
                j.saved = j.done;
                j.status("complete", label);
                // Keep a block manifest only for files verified against a supplied digest.
                if j.expected.is_empty() {
                    self.run.store.clear(&j.id)?;
                }
            }
            Err(_) if self.manual.is_some() => j.status(
                if self.manual == Some(true) {
                    "paused"
                } else {
                    "queued"
                },
                "",
            ),
            Err(_) if retry > 0 && j.retries < 3 => {
                j.retries += 1;
                j.retry_at = Utc::now().timestamp() + retry.max(1 << j.retries) as i64;
                j.status("waiting", "Retry scheduled");
            }
            Err(e) => j.status("failed", &e.to_string()),
        }
        self.run.store.save(&j, self.run.seq)
    }
}
impl Queue {
    pub fn tick(&mut self) -> Result<()> {
        let allowed = self.allowed() && !self.quitting;
        for i in (0..self.workers.len()).rev() {
            let w = &mut self.workers[i];
            w.sample();
            if w.handle.is_finished() {
                self.workers.remove(i).finish()?;
            } else if !allowed {
                w.pause(false);
            }
        }
        if allowed {
            for i in 0..self.jobs.len() {
                if self.workers.len() >= self.policy.slots {
                    break;
                }
                let ready = {
                    let j = self.jobs[i].lock().unwrap();
                    j.state == "queued"
                        || j.state == "waiting" && j.retry_at <= Utc::now().timestamp()
                };
                if ready {
                    self.launch(i)?;
                }
            }
        }
        Ok(())
    }
}
impl Queue {
    pub fn command(&mut self, v: &Value) -> Result<()> {
        let op = v["op"].as_str().unwrap_or("");
        match op {
            #[cfg(target_os = "macos")]
            "secure" => return self.store.secure(),
            "network" => {
                self.network_hold = v["hold"].as_bool().unwrap_or(false);
                return Ok(());
            }
            "quit" => {
                self.quitting = true;
                return Ok(());
            }
            "repair" => {
                let id = v["id"].as_str().unwrap_or("");
                let old = self
                    .jobs
                    .iter()
                    .find(|x| x.lock().unwrap().id == id)
                    .ok_or_else(|| anyhow::anyhow!("Original download missing"))?
                    .lock()
                    .unwrap()
                    .clone();
                ensure!(
                    old.state == "complete"
                        && !old.expected.is_empty()
                        && old.expected == old.digest,
                    "Repair requires an originally verified download"
                );
                old.check_folder()?;
                let mut new = Job::new(
                    &old.url,
                    Path::new(v["path"].as_str().unwrap_or("")),
                    &old.expected,
                )?;
                new.seed = Some((old.id, old.path, old.done));
                return self.add(new);
            }
            "replace" => {
                let id = v["id"].as_str().unwrap_or("");
                let old = self
                    .jobs
                    .iter()
                    .find(|x| x.lock().unwrap().id == id)
                    .ok_or_else(|| anyhow::anyhow!("No source job"))?
                    .lock()
                    .unwrap()
                    .clone();
                ensure!(
                    matches!(old.state.as_str(), "failed" | "paused"),
                    "Pause the original transfer first"
                );
                let hash = v["hash"].as_str().unwrap_or("");
                ensure!(
                    old.expected.is_empty() || old.expected.eq_ignore_ascii_case(hash),
                    "Expected digest differs from original"
                );
                let mut new = Job::new(
                    v["url"].as_str().unwrap_or(""),
                    Path::new(v["path"].as_str().unwrap_or("")),
                    hash,
                )?;
                if let Some(n) = old.total.filter(|_| {
                    !new.expected.is_empty() && !old.tag.is_empty() && old.digest.is_empty()
                }) {
                    new.seed = Some((old.id.clone(), old.part(), n));
                }
                return self.add(new);
            }
            "add" => {
                return self.add(Job::new(
                    v["url"].as_str().unwrap_or(""),
                    Path::new(v["path"].as_str().unwrap_or("")),
                    v["hash"].as_str().unwrap_or(""),
                )?)
            }
            "policy" => {
                let p: Policy = serde_json::from_value(v["policy"].clone())?;
                ensure!(
                    (1..=8).contains(&p.slots)
                        && (1..=8).contains(&p.streams)
                        && (0..24).contains(&p.start)
                        && (0..24).contains(&p.end),
                    "Invalid settings"
                );
                self.store.configure(&p)?;
                self.limit.set(p.limit);
                self.policy = p;
                return Ok(());
            }
            _ => (),
        }
        let id = v["id"].as_str().unwrap_or("");
        let i = self
            .jobs
            .iter()
            .position(|x| x.lock().unwrap().id == id)
            .ok_or_else(|| anyhow::anyhow!("Job no longer available"))?;
        self.control(op, i, v)
    }
}
impl Queue {
    fn reorder(&self) -> Result<()> {
        self.store.reorder(
            &self
                .jobs
                .iter()
                .map(|j| j.lock().unwrap().id.clone())
                .collect::<Vec<_>>(),
        )
    }
    fn control(&mut self, op: &str, i: usize, v: &Value) -> Result<()> {
        let job = self.jobs[i].clone();
        let active = self
            .workers
            .iter_mut()
            .find(|w| Arc::ptr_eq(&w.run.job, &job));
        if op == "cap" {
            let mut j = job.lock().unwrap();
            j.cap = v["cap"].as_u64().unwrap_or(0);
            if let Some(w) = active {
                w.run.local.set(j.cap);
            }
            return self.store.save(&j, i);
        }
        if let Some(w) = active {
            ensure!(op == "pause", "Pause this job first");
            w.pause(true);
            return Ok(());
        }
        let mut j = job.lock().unwrap();
        match op {
            "pause" if j.state != "complete" => j.status("paused", ""),
            "resume" if j.state != "complete" => {
                j.retries = 0;
                j.status("queued", "");
            }
            "remove" => {
                if j.state != "complete" && j.part().exists() {
                    j.check_folder()?;
                    std::fs::remove_file(j.part())?;
                }
                self.store.remove(&j.id)?;
                drop(j);
                self.jobs.remove(i);
                self.reorder()?;
                return Ok(());
            }
            "first" => {
                drop(j);
                self.jobs.remove(i);
                self.jobs.insert(0, job);
                self.reorder()?;

                return Ok(());
            }
            _ => bail!("Action unavailable"),
        }
        self.store.save(&j, i)
    }
}
impl Queue {
    pub fn check_source(&self, id: &str, url: &str, hash: &str) -> Result<()> {
        for x in &self.jobs {
            let j = x.lock().unwrap();
            if j.id == id {
                ensure!(
                    j.url == url && j.expected == hash.to_lowercase(),
                    "Source or digest differs. Use a separate destination."
                );
                return Ok(());
            }
        }
        bail!("Unknown job")
    }
}
