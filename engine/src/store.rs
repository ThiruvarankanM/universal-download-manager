use crate::model::*;
use anyhow::{Result,ensure,Context};
use std::{path::Path,fs::{self,File,OpenOptions},io::Write,sync::Mutex};
use rusqlite::{Connection,params,OptionalExtension};
use chacha20poly1305::{ChaCha20Poly1305,KeyInit,aead::{Aead,AeadCore,OsRng}};

pub struct Store{db:Mutex<Connection>,key:ChaCha20Poly1305,_lock:File}
fn lock(dir:&Path)->Result<File>{
 fs::create_dir_all(dir)?;
 let f=OpenOptions::new().read(true).write(true).create(true).truncate(false).open(dir.join("engine.lock"))?;
 fs2::FileExt::try_lock_exclusive(&f).context("Another engine is using this profile")?;Ok(f)
}
