//! File checks mirrored from pinentry.py: private_file, private_directory and the O_NOFOLLOW
//! helpers. Every check runs on an open descriptor or on lstat.

use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt};
use std::os::unix::io::AsRawFd;
use std::path::Path;

use crate::assuan::invalid;

/// (dev, ino, mtime_ns) identifies a secret's version, as in pinentry.py.
pub type Version = [i64; 3];

pub fn version_of(meta: &fs::Metadata) -> Version {
    [
        meta.dev() as i64,
        meta.ino() as i64,
        meta.mtime() * 1_000_000_000 + meta.mtime_nsec(),
    ]
}

pub fn current_uid() -> u32 {
    // SAFETY: getuid has no preconditions and cannot fail.
    unsafe { libc::getuid() }
}

fn owned_by_us(meta: &fs::Metadata) -> bool {
    meta.uid() == current_uid()
}

/// pinentry.py private_file: O_NOFOLLOW read of a regular file we own, no group or other bits,
/// at most `limit` bytes. A missing file surfaces as NotFound.
pub fn private_file(path: &Path, limit: u64) -> io::Result<(Vec<u8>, Version)> {
    let file = OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC | libc::O_NONBLOCK)
        .open(path)?;
    let meta = file.metadata()?;
    if !meta.file_type().is_file() || !owned_by_us(&meta) {
        return Err(invalid("Not a private regular file"));
    }
    if meta.mode() & 0o077 != 0 || meta.len() > limit {
        return Err(invalid("Unsafe file permissions or size"));
    }
    let version = version_of(&meta);
    let mut data = Vec::new();
    let mut reader = (&file).take(limit + 1);
    reader.read_to_end(&mut data)?;
    if data.len() as u64 > limit {
        return Err(invalid("File too large"));
    }
    Ok((data, version))
}

/// pinentry.py private_directory: a real directory we own, with no group or other bits.
pub fn private_directory(path: &Path) -> io::Result<()> {
    let meta = fs::symlink_metadata(path)?;
    if !meta.file_type().is_dir() || !owned_by_us(&meta) || meta.mode() & 0o077 != 0 {
        return Err(invalid("Unsafe runtime directory"));
    }
    Ok(())
}

/// mkdir(mode=0o700, exist_ok=True).
pub fn create_private_dir(path: &Path) -> io::Result<()> {
    match fs::DirBuilder::new().mode(0o700).create(path) {
        Ok(()) => Ok(()),
        Err(error) if error.kind() == io::ErrorKind::AlreadyExists => Ok(()),
        Err(error) => Err(error),
    }
}

/// The lock file: created 0600 without following symlinks, checked after open.
pub fn open_lock(path: &Path) -> io::Result<File> {
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
        .mode(0o600)
        .open(path)?;
    let meta = file.metadata()?;
    if !meta.file_type().is_file() || !owned_by_us(&meta) || meta.mode() & 0o077 != 0 {
        return Err(invalid("Unsafe lock file"));
    }
    Ok(file)
}

/// The attempt file for writing: truncated after open, checked on the descriptor, as pinentry.py does.
pub fn open_private_write(path: &Path) -> io::Result<File> {
    let file = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
        .mode(0o600)
        .open(path)?;
    let meta = file.metadata()?;
    if !meta.file_type().is_file() || !owned_by_us(&meta) || meta.mode() & 0o077 != 0 {
        return Err(invalid("Unsafe attempt file"));
    }
    Ok(file)
}

pub fn lock_exclusive(file: &File) -> io::Result<()> {
    // SAFETY: the descriptor belongs to `file`, which outlives the call.
    if unsafe { libc::flock(file.as_raw_fd(), libc::LOCK_EX) } == 0 {
        Ok(())
    } else {
        Err(io::Error::last_os_error())
    }
}

/// Writes a small private file atomically: a 0600 temporary file, then rename over the target.
pub fn write_private_atomic(path: &Path, data: &[u8]) -> io::Result<()> {
    let temporary = path.with_extension("tmp");
    let mut file = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
        .mode(0o600)
        .open(&temporary)?;
    file.write_all(data)?;
    file.sync_all()?;
    drop(file);
    fs::rename(&temporary, path)
}
