use crate::{model::*,store::Store,transfer::*};
use anyhow::{Result,ensure,bail};
use chrono::{Utc,Local,Timelike};
use std::{sync::{atomic::{Ordering::SeqCst,AtomicBool,AtomicU64},Arc,Mutex},thread::{self,JoinHandle},time::Instant,path::Path};
use serde_json::{Value,json};
struct Worker{run:Arc<Run>,handle:JoinHandle<Result<()>>,last:u64,time:Instant,manual:Option<bool>}
pub struct Queue{store:Arc<Store>,jobs:Vec<Shared>,policy:Policy,workers:Vec<Worker>,client:reqwest::blocking::Client,limit:Arc<Limiter>,pub quitting:bool}
impl Queue{
 pub fn open(path:&Path)->Result<Self>{
 let store=Arc::new(Store::open(path)?);let policy=store.policy()?;
 let jobs=store.load()?.into_iter().map(|mut j|{
 if matches!(j.state.as_str(),"downloading"|"verifying"|"finalizing"|"pausing"){j.status("queued","Recovering");}
 Arc::new(Mutex::new(j))
 }).collect();
 Ok(Self{store,jobs,limit:Arc::new(Limiter::new(policy.limit)),policy,client:client()?,workers:vec![],quitting:false})
 }
}
