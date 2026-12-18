mod model;
mod queue;
mod store;
mod transfer;
use anyhow::{Result,bail};
use std::{path::Path,thread,time::Duration,io::BufRead,sync::{mpsc,Arc,atomic::{AtomicBool,Ordering}}};
use queue::Queue;
use serde_json::{Value,json};
fn main()->Result<()>{
 let args:Vec<_>=std::env::args().collect();
 match args.get(1).map(String::as_str){
 Some("serve") if args.len()==3=>serve(Path::new(&args[2])),
 Some("get") if (4..=5).contains(&args.len())=>get(&args),
 Some("--version")|Some("--help")|None=>{println!("Universal Download Manager {}\nUsage: udm serve PROFILE | udm get URL DESTINATION [SHA256]",env!("CARGO_PKG_VERSION"));Ok(())}
 _=>bail!("Invalid command. Run udm --help.")
 }
}
