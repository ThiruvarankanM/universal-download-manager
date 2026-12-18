use crate::{model::*,store::Store};
use anyhow::{Result,ensure,Context,bail};
use std::{fs::{File,OpenOptions},io::{Read,Seek,SeekFrom,Write},sync::{Arc,Mutex,atomic::{AtomicBool,AtomicU64,Ordering::SeqCst}},time::{Instant,Duration},thread};
use reqwest::{blocking::{Client,Response},header::*};
use sha2::{Sha256,Digest};
pub type Shared=Arc<Mutex<Job>>;
pub const BLOCK:u64=1024*1024;
pub struct Run{
 pub stop:AtomicBool,pub bytes:AtomicU64,pub job:Shared,pub store:Arc<Store>,pub client:Client,
 pub global:Arc<Limiter>,pub local:Limiter,pub streams:usize,pub retry:AtomicU64,pub seq:usize,
}
impl Run{
 fn check(&self)->Result<()>{ensure!(!self.stop.load(SeqCst),"Paused"); Ok(())}
 fn update(&self,f:impl FnOnce(&mut Job))->Result<()>{
 let mut j=self.job.lock().unwrap(); f(&mut j);self.store.save(&j,self.seq)
 }
}
