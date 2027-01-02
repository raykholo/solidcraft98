//! Files and folders: the person's own, and the few the program keeps.
use sc98_app::{file_name, FileJob, Storage};
use std::{
    fs, io,
    path::{Path, PathBuf},
};

const SAMPLES: [(&str, &[u8]); 4] = [
    (
        "Mounting Plate.sc98",
        include_bytes!("../../../samples/Mounting Plate.sc98"),
    ),
    (
        "Flange.solidcraft",
        include_bytes!("../../../samples/Flange.solidcraft"),
    ),
    (
        "Plate with holes.solidcraft",
        include_bytes!("../../../samples/Plate with holes.solidcraft"),
    ),
    (
        "Revolved parts.solidcraft",
        include_bytes!("../../../samples/Revolved parts.solidcraft"),
    ),
];

/// Files by their full path.
pub struct Disk;
impl Storage for Disk {
    type Error = io::Error;
    fn load(&mut self, name: &str) -> io::Result<Vec<u8>> {
        fs::read(name)
    }
    fn save(&mut self, name: &str, bytes: &[u8]) -> io::Result<()> {
        fs::write(name, bytes)
    }
    fn explain(&self, job: FileJob, name: &str, error: &io::Error) -> Option<String> {
        Some(explain(job, name, error))
    }
}

fn explain(job: FileJob, name: &str, error: &io::Error) -> String {
    let file = file_name(name);
    let folder = Path::new(name).parent().unwrap_or(Path::new(""));
    let place = folder
        .file_name()
        .map_or_else(|| folder.to_string_lossy(), |n| n.to_string_lossy());
    let result = match job {
        FileJob::Open => "was not opened",
        FileJob::Save | FileJob::Export => "was not saved",
    };
    let reason = if !folder.as_os_str().is_empty() && !folder.is_dir() {
        format!("The folder \"{place}\" is not there any more.")
    } else {
        match error.kind() {
            io::ErrorKind::NotFound => {
                format!("The folder \"{place}\" has no file with this name.")
            }
            io::ErrorKind::PermissionDenied if job == FileJob::Open => {
                "You are not allowed to read this file.".into()
            }
            io::ErrorKind::PermissionDenied => {
                format!("You are not allowed to write to the folder \"{place}\".")
            }
            io::ErrorKind::ReadOnlyFilesystem => {
                format!("The disk with the folder \"{place}\" can only be read.")
            }
            io::ErrorKind::StorageFull => {
                format!("The disk with the folder \"{place}\" is full.")
            }
            _ => format!("The system says: {error}"),
        }
    };
    format!("\"{file}\" {result}. {reason}\n\n{}", folder.display())
}

/// Where a window was: its corner and size, in the system's own units.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Place {
    pub x: isize,
    pub y: isize,
    pub width: usize,
    pub height: usize,
}

pub struct Folders {
    parts: PathBuf,
    settings: PathBuf,
}
impl Folders {
    pub fn new(documents: &Path, settings: PathBuf) -> Self {
        Self {
            parts: documents.join("SolidCraft 98"),
            settings,
        }
    }
    pub fn of_this_user() -> Self {
        let var = |name| {
            std::env::var_os(name)
                .filter(|v| !v.is_empty())
                .map(PathBuf::from)
        };
        let home = var(if cfg!(windows) { "USERPROFILE" } else { "HOME" })
            .unwrap_or_else(std::env::temp_dir);
        let (documents, settings) = if cfg!(target_os = "macos") {
            (
                home.join("Documents"),
                home.join("Library/Application Support/SolidCraft 98"),
            )
        } else if cfg!(windows) {
            (
                home.join("Documents"),
                var("APPDATA")
                    .unwrap_or_else(|| home.clone())
                    .join("SolidCraft 98"),
            )
        } else {
            let config = var("XDG_CONFIG_HOME").unwrap_or_else(|| home.join(".config"));
            let documents = fs::read_to_string(config.join("user-dirs.dirs"))
                .ok()
                .and_then(|dirs| documents_line(&dirs, &home))
                .unwrap_or_else(|| home.join("Documents"));
            (documents, config.join("solidcraft98"))
        };
        Self::new(&documents, settings)
    }
    /// The folder for parts. The first use makes it, with the samples in it;
    /// samples that were thrown away later stay away.
    pub fn parts(&self) -> Result<&Path, String> {
        if !self.parts.is_dir() {
            fs::create_dir_all(&self.parts).map_err(|e| {
                let why = match e.kind() {
                    io::ErrorKind::PermissionDenied => "the system did not allow it".into(),
                    io::ErrorKind::StorageFull => "the disk is full".into(),
                    _ => e.to_string(),
                };
                format!(
                    "The folder \"SolidCraft 98\" for your parts could not be made: {why}.\n\n{}",
                    self.parts.display()
                )
            })?;
            for (name, bytes) in SAMPLES {
                // A missing sample is no reason to stop.
                let _ = fs::write(self.parts.join(name), bytes);
            }
        }
        Ok(&self.parts)
    }
    pub fn load_place(&self) -> Option<Place> {
        let text = fs::read_to_string(self.settings.join("window.txt")).ok()?;
        let n: Vec<i64> = text
            .split_whitespace()
            .map(|n| n.parse().ok())
            .collect::<Option<_>>()?;
        match n[..] {
            [x, y, w @ 200..=20000, h @ 200..=20000] if x.abs() < 100_000 && y.abs() < 100_000 => {
                Some(Place {
                    x: x as isize,
                    y: y as isize,
                    width: w as usize,
                    height: h as usize,
                })
            }
            _ => None,
        }
    }
    pub fn save_place(&self, p: Place) -> io::Result<()> {
        fs::create_dir_all(&self.settings)?;
        fs::write(
            self.settings.join("window.txt"),
            format!("{} {} {} {}\n", p.x, p.y, p.width, p.height),
        )
    }
    fn unsaved(&self) -> PathBuf {
        self.settings.join("Unsaved part.sc98")
    }
    /// A copy of work that has no file yet, in case the computer stops or the
    /// system ends the program without asking.
    pub fn keep_unsaved(&self, bytes: &[u8]) -> io::Result<()> {
        fs::create_dir_all(&self.settings)?;
        fs::write(self.unsaved(), bytes)
    }
    pub fn load_unsaved(&self) -> Option<Vec<u8>> {
        fs::read(self.unsaved()).ok()
    }
    pub fn forget_unsaved(&self) {
        let _ = fs::remove_file(self.unsaved());
    }
}
/// The documents folder from a Linux desktop's `user-dirs.dirs`.
fn documents_line(dirs: &str, home: &Path) -> Option<PathBuf> {
    let value = dirs
        .lines()
        .find_map(|l| l.trim().strip_prefix("XDG_DOCUMENTS_DIR="))?
        .trim_matches('"');
    match value.strip_prefix("$HOME/") {
        Some(rest) if !rest.is_empty() => Some(home.join(rest)),
        _ => Some(PathBuf::from(value)).filter(|p| p.is_absolute()),
    }
}

/// The name with the right ending, for dialogs that do not add one.
pub fn with_ending(path: PathBuf, job: FileJob) -> PathBuf {
    let ending = match job {
        FileJob::Open => return path,
        FileJob::Save => "sc98",
        FileJob::Export => "stl",
    };
    let right = path
        .extension()
        .is_some_and(|e| e.eq_ignore_ascii_case(ending));
    if right {
        return path;
    }
    let mut name = path.into_os_string();
    name.push(".");
    name.push(ending);
    name.into()
}
