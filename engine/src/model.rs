use anyhow::{ensure, Result};
use reqwest::Url;
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

#[derive(Clone, Serialize, Deserialize, Debug)]
pub struct Job {
    #[serde(default)]
    pub seed: Option<(String, PathBuf, u64)>,
    pub id: String,
    pub host: String,
    pub path: PathBuf,
    #[serde(default)]
    pub folder_id: Option<(u64, u64)>,
    #[cfg(target_os = "macos")]
    #[serde(default)]
    pub volume_uuid: Option<[u8; 16]>,
    pub state: String,
    pub note: String,
    pub total: Option<u64>,
    pub done: u64,
    pub speed: u64,
    #[serde(default)]
    pub saved: u64,
    #[serde(default)]
    pub active: usize,
    #[serde(default)]
    pub protocol: String,
    pub expected: String,
    pub digest: String,
    pub tag: String,
    #[serde(default)]
    pub resource: String,
    pub queued: i64,
    pub retries: u8,
    pub retry_at: i64,
    pub cap: u64,
    #[serde(default, skip_serializing)]
    pub url: String,
}
pub fn parse(url: &str) -> Result<Url> {
    let mut u = Url::parse(url).map_err(|_| anyhow::anyhow!("Invalid download URL"))?;
    ensure!(
        matches!(u.scheme(), "http" | "https")
            && u.host().is_some()
            && u.username().is_empty()
            && u.password().is_none(),
        "Use HTTP(S) links without embedded credentials"
    );
    u.set_fragment(None);
    Ok(u)
}
impl Job {
    #[cfg(target_os = "macos")]
    fn volume(path: &Path) -> Result<[u8; 16]> {
        use std::os::unix::ffi::OsStrExt;
        let folder = path
            .parent()
            .ok_or_else(|| anyhow::anyhow!("Missing destination"))?;
        let name = std::ffi::CString::new(folder.as_os_str().as_bytes())?;
        let mut attrs = libc::attrlist {
            bitmapcount: libc::ATTR_BIT_MAP_COUNT,
            reserved: 0,
            commonattr: 0,
            volattr: libc::ATTR_VOL_INFO | libc::ATTR_VOL_UUID,
            dirattr: 0,
            fileattr: 0,
            forkattr: 0,
        };
        #[repr(C)]
        struct Volume {
            length: u32,
            uuid: [u8; 16],
        }
        let mut answer = Volume {
            length: 0,
            uuid: [0; 16],
        };
        let length = std::mem::size_of::<Volume>();
        // SAFETY: name is NUL terminated, both C layouts live through the call,
        // and the buffer holds the length followed by the single requested UUID.
        let result = unsafe {
            libc::getattrlist(
                name.as_ptr(),
                std::ptr::addr_of_mut!(attrs).cast(),
                std::ptr::addr_of_mut!(answer).cast(),
                length,
                0,
            )
        };
        ensure!(
            result == 0 && answer.length as usize == length && answer.uuid != [0; 16],
            "Cannot identify the destination volume. Choose an available APFS folder."
        );
        Ok(answer.uuid)
    }
    fn identify(path: &Path) -> Result<Option<(u64, u64)>> {
        let folder = path
            .parent()
            .ok_or_else(|| anyhow::anyhow!("Missing destination"))?;
        let meta = folder
            .metadata()
            .map_err(|_| anyhow::anyhow!("Reconnect the destination and check folder access."))?;
        ensure!(meta.is_dir(), "Destination folder unavailable");
        #[cfg(unix)]
        {
            use std::os::unix::fs::MetadataExt;
            Ok(Some((meta.dev(), meta.ino())))
        }
        #[cfg(not(unix))]
        {
            Ok(None)
        }
    }
    pub fn check_folder(&self) -> Result<()> {
        let current = Self::identify(&self.path)?;
        #[cfg(target_os = "macos")]
        if let Some(volume) = self.volume_uuid {
            ensure!(
                Self::volume(&self.path)? == volume,
                "Destination volume changed. Reconnect the original disk."
            );
            ensure!(
                self.folder_id.map(|(_, ino)| ino) == current.map(|(_, ino)| ino),
                "Destination folder changed. Restore the original folder or download a new copy."
            );
            return Ok(());
        }
        ensure!(
            self.folder_id.is_none() || self.folder_id == current,
            "Destination folder changed. Restore the original folder or download a new copy."
        );
        Ok(())
    }
    pub fn new(link: &str, path: &Path, hash: &str) -> Result<Self> {
        let url = parse(link)?;
        let expected = hash.trim().to_lowercase();
        ensure!(
            expected.is_empty()
                || expected.len() == 64 && expected.bytes().all(|b| b.is_ascii_hexdigit()),
            "Expected SHA-256 must have 64 hexadecimal digits"
        );
        ensure!(
            path.is_absolute()
                && path.file_name().is_some()
                && path.parent().is_some_and(Path::is_dir),
            "Choose an existing destination folder"
        );
        ensure!(
            path.symlink_metadata().is_err(),
            "Destination already exists"
        );
        Ok(Self {
            seed: None,
            id: uuid::Uuid::new_v4().to_string(),
            host: url.host_str().unwrap().to_string(),
            path: path.into(),
            folder_id: Self::identify(path)?,
            #[cfg(target_os = "macos")]
            volume_uuid: Some(Self::volume(path)?),
            state: "queued".into(),
            note: String::new(),
            total: None,
            done: 0,
            speed: 0,
            saved: 0,
            active: 0,
            protocol: String::new(),
            expected,
            digest: String::new(),
            tag: String::new(),
            resource: String::new(),
            queued: chrono::Utc::now().timestamp(),
            retries: 0,
            retry_at: 0,
            cap: 0,
            url: url.into(),
        })
    }
}
impl Job {
    pub fn part(&self) -> PathBuf {
        self.path.with_file_name(format!(".udm-{}.part", self.id))
    }
    pub fn status(&mut self, state: &str, note: &str) {
        self.state = state.to_string();
        self.note = note.to_string();
        self.speed = 0;
    }
}
#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Policy {
    pub slots: usize,
    pub streams: usize,
    pub limit: u64,
    pub start: i32,
    pub end: i32,
    pub hold: bool,
}
impl Default for Policy {
    fn default() -> Self {
        Self {
            slots: 3,
            streams: 4,
            limit: 0,
            start: 0,
            end: 0,
            hold: false,
        }
    }
}
impl Policy {
    pub fn allows(&self, h: i32) -> bool {
        !self.hold
            && if self.start == self.end {
                true
            } else if self.start < self.end {
                (self.start..self.end).contains(&h)
            } else {
                h >= self.start || h < self.end
            }
    }
}
pub fn check_range(value: &str, begin: u64, end: u64) -> Result<u64> {
    let (span, len) = value
        .strip_prefix("bytes ")
        .and_then(|s| s.split_once('/'))
        .ok_or_else(|| anyhow::anyhow!("Missing Content-Range"))?;
    let n = len.parse::<u64>()?;
    ensure!(
        begin < end && end <= n && n <= i64::MAX as u64 && span == format!("{}-{}", begin, end - 1),
        "Unexpected range bounds"
    );
    Ok(n)
}
#[test]
fn range_bounds() {
    assert_eq!(
        check_range(
            "bytes 4294967296-4294967299/4294967300",
            1 << 32,
            (1 << 32) + 4
        )
        .unwrap(),
        4294967300
    );
    for v in ["bytes 0-4/5", "bytes 0-3/2", "bytes */4", "bytes 0-3/*"] {
        assert!(check_range(v, 0, 4).is_err());
    }
}
#[test]
fn hours() {
    let mut p = Policy {
        start: 23,
        end: 6,
        ..Default::default()
    };
    assert!(p.allows(0) && p.allows(23) && !p.allows(6));
    p.hold = true;
    assert!(!p.allows(0));
}
