use super::{files::Roots, Shared};
use base64::{engine::general_purpose::STANDARD, Engine};
use serde_json::{json, Value};
use std::{
    ffi::{CString, OsStr},
    fs::{self, File, Metadata},
    io::{self, Read, Seek, SeekFrom},
    os::{
        fd::{AsRawFd, FromRawFd},
        unix::{ffi::OsStrExt, fs::MetadataExt},
    },
    path::{Path, PathBuf},
};

const MAX_RANGE: u64 = 256 * 1024;
const CHANGED: &str = "This track changed during playback. Open it again to continue.";

/// A paired connection can read one track at a time. Pin the opened file so
/// that replacing its directory entry cannot switch an in-flight read.
#[derive(Default)]
pub(super) struct Stream(Option<TrackReader>);

struct TrackReader {
    path: PathBuf,
    file: File,
    metadata: Metadata,
    modified: i64,
    revision: u64,
}

impl Stream {
    pub(super) fn open(
        &mut self,
        roots: &Roots,
        shared: &Shared,
        request: &Value,
    ) -> Result<Value, String> {
        let path = requested_path(request)?;
        let revision = track_revision(shared, path, None)?;
        let format = path
            .extension()
            .and_then(OsStr::to_str)
            .ok_or("This track has no recognized file extension")?
            .to_ascii_lowercase();
        let canonical = roots.audio(path)?;
        let file = open_without_links(&canonical).map_err(|error| error.to_string())?;
        let metadata = file.metadata().map_err(|error| error.to_string())?;
        if !metadata.is_file() {
            return Err("This track is not a regular audio file".into());
        }
        // The wire timestamp has nanosecond precision and supports dates
        // before the Unix epoch.
        let modified = (i128::from(metadata.mtime()) * 1_000_000_000
            + i128::from(metadata.mtime_nsec()))
        .try_into()
        .map_err(|_| "This track has an invalid modification time")?;
        let length = metadata.len();
        let track = TrackReader {
            path: path.into(),
            file,
            metadata,
            modified,
            revision,
        };
        track.check_path()?;
        self.0 = Some(track);
        Ok(json!({"size":length,"modified":modified,"format":format}))
    }

    pub(super) fn read(&mut self, shared: &Shared, request: &Value) -> Result<Value, String> {
        let path = requested_path(request)?;
        let track = self
            .0
            .as_mut()
            .filter(|track| track.path == path)
            .ok_or("Open this track before requesting audio")?;
        let size = track.metadata.len();
        if request["size"].as_u64() != Some(size)
            || request["modified"].as_i64() != Some(track.modified)
        {
            return Err(CHANGED.into());
        }
        let offset = request["offset"]
            .as_u64()
            .filter(|offset| *offset <= size)
            .ok_or("Invalid audio range offset")?;
        let length = request["length"]
            .as_u64()
            .filter(|length| (1..=MAX_RANGE).contains(length))
            .ok_or("Invalid audio range length")?;
        track.revision = track_revision(shared, path, Some(track.revision))?;

        let mut bytes = vec![0; length.min(size - offset) as usize];
        let result = track
            .file
            .seek(SeekFrom::Start(offset))
            .and_then(|_| track.file.read_exact(&mut bytes));
        track.check_path()?;
        result.map_err(|error| error.to_string())?;
        Ok(json!({"data":STANDARD.encode(bytes)}))
    }
}

impl TrackReader {
    fn check_path(&self) -> Result<(), String> {
        // lstat also catches a changed path while the original descriptor is
        // still readable. Never publish bytes from a mutated file.
        let current = fs::symlink_metadata(&self.path).map_err(|_| CHANGED)?;
        let expected = &self.metadata;
        if !current.is_file()
            || (current.dev(), current.ino()) != (expected.dev(), expected.ino())
            || current.len() != expected.len()
            || (current.mtime(), current.mtime_nsec()) != (expected.mtime(), expected.mtime_nsec())
            || (current.ctime(), current.ctime_nsec()) != (expected.ctime(), expected.ctime_nsec())
        {
            return Err(CHANGED.into());
        }
        Ok(())
    }
}

fn requested_path(request: &Value) -> Result<&Path, String> {
    request["path"]
        .as_str()
        .map(Path::new)
        .ok_or_else(|| "Missing track path".into())
}

fn track_revision(shared: &Shared, path: &Path, cached: Option<u64>) -> Result<u64, String> {
    let (library, revision) = {
        let snapshot = shared.snapshot.lock().map_err(|error| error.to_string())?;
        if Some(snapshot.revision) == cached {
            return Ok(snapshot.revision);
        }
        (snapshot.library.clone(), snapshot.revision)
    };
    if !library.tracks.iter().any(|track| track.path == path) {
        return Err("This track is not in the paired library".into());
    }
    Ok(revision)
}

fn open_without_links(canonical: &Path) -> io::Result<File> {
    let mut directory = File::open("/")?;
    let parent = canonical.parent().ok_or(io::ErrorKind::InvalidInput)?;
    for part in parent.strip_prefix("/").map_err(io::Error::other)? {
        directory = open_at(&directory, part, libc::O_DIRECTORY)?;
    }
    let name = canonical.file_name().ok_or(io::ErrorKind::InvalidInput)?;
    // O_NONBLOCK prevents waiting on a FIFO substituted for the audio file.
    open_at(&directory, name, libc::O_NONBLOCK)
}

fn open_at(directory: &File, name: &OsStr, flags: libc::c_int) -> io::Result<File> {
    let name = CString::new(name.as_bytes())?;
    // Each directory is pinned and its next component may not be a symlink.
    let fd = unsafe {
        libc::openat(
            directory.as_raw_fd(),
            name.as_ptr(),
            libc::O_RDONLY | libc::O_NOFOLLOW | libc::O_CLOEXEC | flags,
        )
    };
    if fd < 0 {
        return Err(io::Error::last_os_error());
    }
    // openat returned a new descriptor owned by this caller.
    Ok(unsafe { File::from_raw_fd(fd) })
}
