use crate::model::*;
use anyhow::{ensure, Context, Result};
use chacha20poly1305::{
    aead::{Aead, AeadCore, OsRng},
    ChaCha20Poly1305, KeyInit,
};
use rusqlite::{params, Connection, OptionalExtension};
use std::{
    fs::{self, File, OpenOptions},
    io::Write,
    path::Path,
    sync::Mutex,
};

pub struct Store {
    db: Mutex<Connection>,
    key: ChaCha20Poly1305,
    _lock: File,
}
fn lock(dir: &Path) -> Result<File> {
    fs::create_dir_all(dir)?;
    let f = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(dir.join("engine.lock"))?;
    fs2::FileExt::try_lock_exclusive(&f).context("Another engine is using this profile")?;
    Ok(f)
}
fn key(dir: &Path) -> Result<ChaCha20Poly1305> {
    let path = dir.join("source.key");
    if !path.exists() {
        let mut opts = OpenOptions::new();
        opts.write(true).create_new(true);
        #[cfg(unix)]
        {
            use std::os::unix::fs::OpenOptionsExt;
            opts.mode(0o600);
        }
        let mut f = opts.open(&path)?;
        f.write_all(&ChaCha20Poly1305::generate_key(&mut OsRng))?;
        f.sync_all()?;
    }
    ChaCha20Poly1305::new_from_slice(&fs::read(path)?)
        .map_err(|_| anyhow::anyhow!("Invalid profile key"))
}
impl Store {
    pub fn open(dir: &Path) -> Result<Self> {
        let guard = lock(dir)?;
        let key = key(dir)?;
        let db = Connection::open(dir.join("downloads.sqlite"))?;
        db.execute_batch("PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON;
 CREATE TABLE IF NOT EXISTS queue (id TEXT PRIMARY KEY, seq INTEGER, job TEXT, source BLOB);
 CREATE TABLE IF NOT EXISTS pieces (id TEXT REFERENCES queue ON DELETE CASCADE, start INTEGER, stop INTEGER, digest BLOB, PRIMARY KEY(id,start));
 CREATE TABLE IF NOT EXISTS settings (id INTEGER PRIMARY KEY, config TEXT);")?;
        Ok(Self {
            db: Mutex::new(db),
            key,
            _lock: guard,
        })
    }
}
impl Store {
    pub fn save(&self, j: &Job, seq: usize) -> Result<()> {
        let nonce = ChaCha20Poly1305::generate_nonce(&mut OsRng);
        let mut data = nonce.to_vec();
        data.extend(
            self.key
                .encrypt(&nonce, j.url.as_bytes())
                .map_err(|_| anyhow::anyhow!("Cannot encrypt source"))?,
        );
        self.db.lock().unwrap().execute("INSERT INTO queue VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET job=excluded.job,source=excluded.source",params![j.id,seq,serde_json::to_string(j)?,data])?;
        Ok(())
    }
    pub fn reorder(&self, ids: &[String]) -> Result<()> {
        let mut db = self.db.lock().unwrap();
        let tx = db.transaction()?;
        for (seq, id) in ids.iter().enumerate() {
            tx.execute("UPDATE queue SET seq=? WHERE id=?", params![seq, id])?;
        }
        tx.commit()?;
        Ok(())
    }
    pub fn remove(&self, id: &str) -> Result<()> {
        self.db
            .lock()
            .unwrap()
            .execute("DELETE FROM queue WHERE id=?", [id])?;
        Ok(())
    }
}
impl Store {
    pub fn load(&self) -> Result<Vec<Job>> {
        let db = self.db.lock().unwrap();
        let mut q = db.prepare("SELECT job,source FROM queue ORDER BY seq,rowid")?;
        let mut rows = q.query([])?;
        let mut list = Vec::new();
        while let Some(r) = rows.next()? {
            let mut j: Job = serde_json::from_str(&r.get::<_, String>(0)?)?;
            let data: Vec<u8> = r.get(1)?;
            ensure!(data.len() >= 28, "Damaged encrypted source");
            j.url = String::from_utf8(
                self.key
                    .decrypt((&data[..12]).into(), &data[12..])
                    .map_err(|_| anyhow::anyhow!("Could not open stored link"))?,
            )?;
            list.push(j);
        }
        Ok(list)
    }
}
impl Store {
    pub fn policy(&self) -> Result<Policy> {
        let raw: Option<String> = self
            .db
            .lock()
            .unwrap()
            .query_row("SELECT config FROM settings WHERE id=1", [], |r| r.get(0))
            .optional()?;
        Ok(raw
            .map(|s| serde_json::from_str(&s))
            .transpose()?
            .unwrap_or_default())
    }
    pub fn configure(&self, p: &Policy) -> Result<()> {
        self.db.lock().unwrap().execute(
            "REPLACE INTO settings VALUES(1,?)",
            [serde_json::to_string(p)?],
        )?;
        Ok(())
    }
}
impl Store {
    pub fn record(&self, id: &str, start: u64, end: u64, digest: &[u8]) -> Result<()> {
        self.db.lock().unwrap().execute(
            "REPLACE INTO pieces VALUES(?,?,?,?)",
            params![id, start, end, digest],
        )?;
        Ok(())
    }
    pub fn clear(&self, id: &str) -> Result<()> {
        self.db
            .lock()
            .unwrap()
            .execute("DELETE FROM pieces WHERE id=?", [id])?;
        Ok(())
    }
    pub fn pieces(&self, id: &str) -> Result<Vec<(u64, u64, Vec<u8>)>> {
        let db = self.db.lock().unwrap();
        let mut q = db.prepare("SELECT start,stop,digest FROM pieces WHERE id=? ORDER BY start")?;
        let rows = q.query_map([id], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }
}
