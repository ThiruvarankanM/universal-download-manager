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
    dir: std::path::PathBuf,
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
    #[cfg(target_os = "macos")]
    if dir.join("keychain.id").exists() {
        let account = fs::read_to_string(dir.join("keychain.id"))?;
        let data = security_framework::passwords::get_generic_password(
            "io.github.thiruvarankanm.udm.sources",
            &account,
        )
        .context("Unlock Keychain to read the download queue")?;
        return ChaCha20Poly1305::new_from_slice(&data)
            .map_err(|_| anyhow::anyhow!("Invalid Keychain entry"));
    }
    ensure!(
        path.exists() || !dir.join("downloads.sqlite").exists(),
        "Missing source key. Restore your profile backup."
    );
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
        let version: i32 = db.pragma_query_value(None, "user_version", |row| row.get(0))?;
        ensure!(
            version <= 1,
            "Newer UDM database. Update the app to open it."
        );
        if version == 0
            && db.query_row(
                "SELECT count(*) FROM sqlite_master WHERE name='queue'",
                [],
                |row| row.get::<_, i32>(0),
            )? > 0
        {
            let backup = dir.join("before-v1.sqlite");
            if !backup.exists() {
                db.execute("VACUUM INTO ?", [backup.to_string_lossy().as_ref()])?;
            }
        }
        db.execute_batch("PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON; BEGIN IMMEDIATE;
 CREATE TABLE IF NOT EXISTS queue (id TEXT PRIMARY KEY, seq INTEGER, job TEXT, source BLOB);
 CREATE TABLE IF NOT EXISTS pieces (id TEXT REFERENCES queue ON DELETE CASCADE, start INTEGER, stop INTEGER, digest BLOB, PRIMARY KEY(id,start));
 CREATE TABLE IF NOT EXISTS settings (id INTEGER PRIMARY KEY, config TEXT); PRAGMA user_version=1; COMMIT;")?;
        Ok(Self {
            db: Mutex::new(db),
            key,
            _lock: guard,
            dir: dir.to_owned(),
        })
    }
}
impl Store {
    pub fn keychain(&self) -> bool {
        self.dir.join("keychain.id").exists()
    }
    #[cfg(target_os = "macos")]
    pub fn secure(&self) -> Result<()> {
        use security_framework::passwords::*;
        if self.keychain() {
            return Ok(());
        }
        let file = self.dir.join("source.key");
        let data = fs::read(&file)?;
        let check = ChaCha20Poly1305::new_from_slice(&data)
            .map_err(|_| anyhow::anyhow!("Invalid local key"))?;
        let nonce = ChaCha20Poly1305::generate_nonce(&mut OsRng);
        let probe = self
            .key
            .encrypt(&nonce, b"verify".as_slice())
            .map_err(|_| anyhow::anyhow!("Key validation failed"))?;
        ensure!(
            check.decrypt(&nonce, probe.as_slice()).is_ok(),
            "Profile key changed"
        );
        let account = uuid::Uuid::new_v4().to_string();
        let service = "io.github.thiruvarankanm.udm.sources";
        set_generic_password(service, &account, &data)?;
        ensure!(
            get_generic_password(service, &account)? == data,
            "Could not verify Keychain write"
        );
        let tmp = self.dir.join("keychain.pending");
        let mut marker = File::create(&tmp)?;
        marker.write_all(account.as_bytes())?;
        marker.sync_all()?;
        fs::rename(tmp, self.dir.join("keychain.id"))?;
        File::open(&self.dir)?.sync_all()?;
        fs::remove_file(file)?;
        Ok(())
    }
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
    pub fn record_batch(&self, id: &str, blocks: &[(u64, u64, Vec<u8>)]) -> Result<()> {
        let mut conn = self.db.lock().unwrap();
        let tx = conn.transaction()?;
        {
            let mut statement = tx.prepare_cached("REPLACE INTO pieces VALUES(?,?,?,?)")?;
            for (a, b, hash) in blocks {
                statement.execute(params![id, a, b, hash])?;
            }
        }
        tx.commit()?;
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
