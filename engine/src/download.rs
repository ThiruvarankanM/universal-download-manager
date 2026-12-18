use super::*;
fn prepare(j:&Job)->Result<()>{
 let path=j.part();
 if let Ok(m)=path.symlink_metadata(){
 ensure!(m.is_file(),"Unsafe partial path");
 #[cfg(unix)]{use std::os::unix::fs::MetadataExt; ensure!(m.nlink()==1,"Partial already linked");}
 }else{
 let f=OpenOptions::new().write(true).create_new(true).open(path)?;
 f.sync_all()?;
 }
 Ok(())
}
#[cfg(target_os="macos")]
fn quarantine(j:&Job)->Result<()>{
 let mark=format!("0081;{:x};Universal Download Manager;{}",chrono::Utc::now().timestamp(),j.id);
 xattr::set(j.part(),"com.apple.quarantine",mark.as_bytes()).context("Could not set quarantine metadata")?;
 Ok(())
}
#[cfg(not(target_os="macos"))]
fn quarantine(_: &Job)->Result<()>{Ok(())}
fn digest(path:&std::path::Path,run:&Run)->Result<String>{
 let mut h=Sha256::new();let mut file=File::open(path)?;let mut buf=vec![0;256*1024];
 loop{run.check()?;let n=file.read(&mut buf)?;if n==0{break} h.update(&buf[..n]);}
 Ok(hex::encode(h.finalize()))
}
