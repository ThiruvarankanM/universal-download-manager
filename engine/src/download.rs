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
