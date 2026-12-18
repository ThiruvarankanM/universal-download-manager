mod model;
mod queue;
mod store;
mod transfer;
use anyhow::{bail, Result};
use queue::Queue;
use serde_json::{json, Value};
use std::{
    io::BufRead,
    path::Path,
    sync::{
        atomic::{AtomicBool, Ordering},
        mpsc, Arc,
    },
    thread,
    time::Duration,
};
fn main() -> Result<()> {
    let args: Vec<_> = std::env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("serve") if args.len() == 3 => serve(Path::new(&args[2])),
        Some("get") if (4..=5).contains(&args.len()) => get(&args),
        Some("--version") | Some("--help") | None => {
            println!("Universal Download Manager {}\nUsage: udm serve PROFILE | udm get URL DESTINATION [SHA256]",env!("CARGO_PKG_VERSION"));
            Ok(())
        }
        _ => bail!("Invalid command. Run udm --help."),
    }
}
fn serve(path: &Path) -> Result<()> {
    let mut q = Queue::open(path)?;
    let (tx, rx) = mpsc::channel();
    thread::spawn(move || {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            if tx.send(line).is_err() {
                return;
            }
        }
        let _ = tx.send(json!({"op":"quit"}).to_string());
    });
    let mut last = String::new();
    loop {
        if let Ok(line) = rx.recv_timeout(Duration::from_millis(160)) {
            let command = serde_json::from_str::<Value>(&line);
            let result = command
                .map_err(anyhow::Error::from)
                .and_then(|v| q.command(&v));
            if let Err(e) = result {
                println!("{}", json!({"error":e.to_string()}));
            }
            last.clear();
        }
        q.tick()?;
        let line = q.snapshot().to_string();
        if line != last {
            println!("{line}");
            last = line;
        }
        if q.quitting && q.idle() {
            return Ok(());
        }
    }
}
fn get(args: &[String]) -> Result<()> {
    let path = std::path::absolute(&args[3])?;
    let dir = path.parent().unwrap().join(".udm");
    let mut q = Queue::open(&dir)?;
    let hash = args.get(4).map(String::as_str).unwrap_or("");
    let url = model::parse(&args[2])?;
    let mut found = false;
    for item in q.snapshot()["jobs"].as_array().unwrap() {
        if item["path"] == path.to_string_lossy().as_ref() {
            let id = item["id"].as_str().unwrap();
            if item["state"] == "complete" && !path.exists() {
                q.command(&json!({"op":"remove","id":id}))?;
                continue;
            }
            q.check_source(id, url.as_str(), hash)?;
            if item["state"] == "complete" {
                bail!("File already exists")
            }
            q.command(&json!({"op":"resume","id":id}))?;
            found = true;
        } else if item["state"] != "complete" {
            q.command(&json!({"op":"pause","id":item["id"]}))?;
        }
    }
    if !found {
        q.add(model::Job::new(&args[2], &path, hash)?)?;
    }
    drive(q, &path)
}
fn drive(mut q: Queue, path: &Path) -> Result<()> {
    let flag = Arc::new(AtomicBool::new(false));
    let f = flag.clone();
    ctrlc::set_handler(move || f.store(true, Ordering::SeqCst))?;
    loop {
        if flag.load(Ordering::SeqCst) {
            q.quitting = true;
        }
        q.tick()?;
        let data = q.snapshot();
        let job = data["jobs"]
            .as_array()
            .unwrap()
            .iter()
            .find(|j| j["path"] == path.to_string_lossy().as_ref())
            .unwrap();
        if q.idle() {
            if q.quitting {
                bail!("Interrupted")
            }
            match job["state"].as_str() {
                Some("complete") => {
                    println!("{}", job["digest"]);
                    return Ok(());
                }
                Some("failed") => bail!("{}", job["note"]),
                _ => (),
            }
        }
        thread::sleep(Duration::from_millis(100));
    }
}
