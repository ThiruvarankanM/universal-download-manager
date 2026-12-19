use super::*;
fn prepare(j: &Job) -> Result<()> {
    let path = j.part();
    if let Ok(m) = path.symlink_metadata() {
        ensure!(m.is_file(), "Unsafe partial path");
        #[cfg(unix)]
        {
            use std::os::unix::fs::MetadataExt;
            ensure!(m.nlink() == 1, "Partial already linked");
        }
    } else {
        let f = OpenOptions::new().write(true).create_new(true).open(path)?;
        f.sync_all()?;
    }
    Ok(())
}
#[cfg(target_os = "macos")]
fn quarantine(j: &Job) -> Result<()> {
    let mark = format!(
        "0081;{:x};Universal Download Manager;{}",
        chrono::Utc::now().timestamp(),
        j.id
    );
    xattr::set(j.part(), "com.apple.quarantine", mark.as_bytes())
        .context("Could not set quarantine metadata")?;
    Ok(())
}
#[cfg(not(target_os = "macos"))]
fn quarantine(_: &Job) -> Result<()> {
    Ok(())
}
fn digest(path: &std::path::Path, run: &Run) -> Result<String> {
    let mut h = Sha256::new();
    let mut file = File::open(path)?;
    let mut buf = vec![0; 256 * 1024];
    loop {
        run.check()?;
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        h.update(&buf[..n]);
    }
    Ok(hex::encode(h.finalize()))
}
impl Run {
    fn publish(&self, j: &Job, n: u64) -> Result<()> {
        self.update(|x| {
            x.done = n;
            x.total = Some(n);
            x.status("verifying", "Checking SHA-256")
        })?;
        let file = OpenOptions::new().write(true).open(j.part())?;
        file.set_len(n)?;
        file.sync_all()?;
        let hash = digest(&j.part(), self)?;
        self.update(|x| x.digest = hash.clone())?;
        ensure!(
            j.expected.is_empty() || hash == j.expected,
            "SHA-256 mismatch. File held back."
        );
        quarantine(j)?;
        self.check()?;
        self.update(|x| x.status("finalizing", "Saving file"))?;
        std::fs::hard_link(j.part(), &j.path)
            .context("Cannot publish. Check name and filesystem support for hard links.")?;
        std::fs::remove_file(j.part())?;
        Ok(())
    }
}
impl Run {
    fn reconcile(&self, j: &Job) -> Result<bool> {
        if j.path.symlink_metadata().is_err() {
            return Ok(false);
        }
        ensure!(
            j.path.symlink_metadata()?.is_file()
                && !j.digest.is_empty()
                && (j.expected.is_empty() || j.expected == j.digest)
                && digest(&j.path, self)? == j.digest,
            "Destination exists. Choose another name."
        );
        if j.part().is_file() && digest(&j.part(), self)? == j.digest {
            std::fs::remove_file(j.part())?;
        }
        Ok(true)
    }
}
impl Run {
    fn single(&self, j: &Job, mut r: Response) -> Result<u64> {
        ensure!(r.status() == 200, "Expected a complete file");
        let size = r.content_length();
        self.store.clear(&j.id)?;
        self.bytes.store(0, SeqCst);
        self.update(|x| {
            x.tag.clear();
            x.total = size;
            x.done = 0;
            x.note = "Single stream".into()
        })?;
        let mut f = OpenOptions::new()
            .write(true)
            .truncate(true)
            .open(j.part())?;
        Ok(self.copy(&mut r, &mut f, size)?.0)
    }
}
impl Run {
    fn fresh(&self, j: &mut Job) -> Result<u64> {
        let permit = self.permit()?;
        if self.streams == 1 || j.host == "github.com" {
            return self.single(j, self.request(j, None)?);
        }
        let r = match self.request(j, Some((0, BLOCK))) {
            Err(e) if e.to_string().starts_with("File size or range") => {
                return self.single(j, self.request(j, None)?)
            }
            other => other?,
        };
        if r.status() == 200 {
            return self.single(j, r);
        }
        let tag = header(&r, ETAG).to_string();
        let text = header(&r, CONTENT_RANGE);
        let n = text.rsplit('/').next().unwrap_or("").parse::<u64>()?;
        let first = end(0, n);
        check_range(text, 0, first)?;
        if !strong(&tag) {
            drop(r);
            return self.single(j, self.request(j, None)?);
        }
        self.store.clear(&j.id)?;
        j.resource = hex::encode(Sha256::digest(r.url().as_str().as_bytes()));
        j.tag = tag;
        j.total = Some(n);
        self.update(|x| {
            x.resource = j.resource.clone();
            x.tag = j.tag.clone();
            x.total = Some(n);
            x.note = "Resumable".into()
        })?;
        self.piece(j, r, 0, first)?;
        drop(permit);
        self.parallel(j, n)?;
        Ok(n)
    }
}
impl Run {
    pub fn execute(&self) -> Result<()> {
        let mut j = self.job.lock().unwrap().clone();
        if self.reconcile(&j)? {
            return Ok(());
        }
        prepare(&j)?;
        let n = if let Some(n) = j.total.filter(|_| strong(&j.tag)) {
            self.parallel(&j, n)?;
            n
        } else {
            self.fresh(&mut j)?
        };
        self.check()?;
        self.publish(&j, n)
    }
}
