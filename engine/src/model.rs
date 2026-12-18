use anyhow::{ensure,Result};
use serde::{Deserialize,Serialize};
use std::path::{Path,PathBuf};
use reqwest::Url;

#[derive(Clone,Serialize,Deserialize,Debug)]
pub struct Job {
 pub id:String,pub host:String,pub path:PathBuf,pub state:String,pub note:String,
 pub total:Option<u64>,pub done:u64,pub speed:u64,pub expected:String,pub digest:String,
 pub tag:String,pub queued:i64,pub retries:u8,pub retry_at:i64,pub cap:u64,
 #[serde(default,skip_serializing)] pub url:String,
}
pub fn parse(url:&str)->Result<Url>{
 let mut u=Url::parse(url).map_err(|_|anyhow::anyhow!("Invalid download URL"))?;
 ensure!(matches!(u.scheme(),"http"|"https") && u.host().is_some() && u.username().is_empty() && u.password().is_none(),"Use HTTP(S) links without embedded credentials");
 u.set_fragment(None); Ok(u)
}
