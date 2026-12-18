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
pub struct Limiter{pub rate:AtomicU64,next:Mutex<Instant>}
impl Limiter{
 pub fn new(rate:u64)->Self{Self{rate:AtomicU64::new(rate),next:Mutex::new(Instant::now())}}
 fn take(&self,n:usize,run:&Run)->Result<()>{
 let rate=self.rate.load(SeqCst); if rate==0{return Ok(())}
 let due={let mut next=self.next.lock().unwrap();let t=(*next).max(Instant::now()); *next=t+Duration::from_secs_f64(n as f64/rate as f64);t};
 while Instant::now()<due && self.rate.load(SeqCst)==rate {run.check()?;thread::sleep(due.saturating_duration_since(Instant::now()).min(Duration::from_millis(40)));}
 Ok(())
 }
 pub fn set(&self,rate:u64){self.rate.store(rate,SeqCst);*self.next.lock().unwrap()=Instant::now();}
}
pub fn client()->Result<Client>{
 Ok(Client::builder().connect_timeout(Duration::from_secs(12)).timeout(None).user_agent(concat!("UniversalDownloadManager/",env!("CARGO_PKG_VERSION"))).redirect(reqwest::redirect::Policy::custom(|a|{
 if a.previous().len()>=8 || (a.url().scheme()=="http" && a.previous().iter().any(|u|u.scheme()=="https")){a.error("Unsafe or excessive redirects")}else{a.follow()}
 })).build()?)
}
fn header(r:&Response,k:HeaderName)->&str{r.headers().get(k).and_then(|h|h.to_str().ok()).unwrap_or("")}
fn inspect(r:&Response,j:&Job)->Result<()>{
 let encoding=header(r,CONTENT_ENCODING);
 ensure!(encoding.is_empty()||encoding.eq_ignore_ascii_case("identity"),"Server returned encoded bytes. Choose a direct link.");
 let ext=j.path.extension().unwrap_or_default().to_string_lossy().to_lowercase();
 ensure!(!header(r,CONTENT_TYPE).to_ascii_lowercase().starts_with("text/html") || matches!(ext.as_str(),"htm"|"html"),"Received a web page. Check sign-in or replace the link.");
 Ok(())
}
fn strong(tag:&str)->bool{tag.len()>=2&&tag.starts_with('"')&&tag.ends_with('"')&&!tag[1..tag.len()-1].contains('"')}
