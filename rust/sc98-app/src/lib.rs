//! SolidCraft 98's single-threaded program, shared by terminal and board hosts.
#![no_std]
#![forbid(unsafe_code)]
extern crate alloc;

mod window;
pub use window::{file_name, file_stem, About, FileJob, Pointer, Request};

use alloc::{
    format,
    string::{String, ToString},
    vec,
    vec::Vec,
};
use sc98_core::{Feature, FeatureKind as K, Part};
pub use sc98_pixels::app::{Command, Layout};
use sc98_pixels::{
    app::{self, Action, Dialog, Event as UiEvent, Key as UiKey},
    draw::{Canvas, Rect},
    framebuffer::{Color, Framebuffer},
    model::{self, Part as PixelPart, Triangle, Vec3},
    view::Visibility,
    widgets::{self, ButtonState},
};
use sc98_term::{Button, Event, Frame, Key, Modifiers, MouseKind, Size, Wheel};

/// Storage names are supplied by the user; hosts decide how to resolve them.
pub trait Storage {
    type Error;
    fn load(&mut self, name: &str) -> Result<Vec<u8>, Self::Error>;
    fn save(&mut self, name: &str, bytes: &[u8]) -> Result<(), Self::Error>;
    /// What went wrong, in words for the person: which file or folder, and what
    /// happened to it. `None` shows a general message.
    fn explain(&self, _job: FileJob, _name: &str, _error: &Self::Error) -> Option<String> {
        None
    }
}

/// Small bounded file store for boards. Contents are lost on reset.
pub struct RamStorage {
    files: Vec<(String, Vec<u8>)>,
    limit: usize,
}
#[derive(Debug, PartialEq, Eq)]
pub enum RamError {
    NotFound,
    Full,
}
impl RamStorage {
    pub fn new(limit: usize) -> Self {
        Self {
            files: Vec::new(),
            limit,
        }
    }
    pub fn used(&self) -> usize {
        self.files.iter().map(|(_, b)| b.len()).sum()
    }
}
impl Storage for RamStorage {
    type Error = RamError;
    fn load(&mut self, name: &str) -> Result<Vec<u8>, RamError> {
        self.files
            .iter()
            .find(|(n, _)| n == name)
            .map(|(_, b)| b.clone())
            .ok_or(RamError::NotFound)
    }
    fn save(&mut self, name: &str, bytes: &[u8]) -> Result<(), RamError> {
        let old = self
            .files
            .iter()
            .find(|(n, _)| n == name)
            .map_or(0, |(_, b)| b.len());
        if self.used() - old + bytes.len() > self.limit
            || (old == 0 && !self.files.iter().any(|(n, _)| n == name) && self.files.len() >= 8)
            || name.len() > 240
        {
            return Err(RamError::Full);
        }
        if let Some((_, b)) = self.files.iter_mut().find(|(n, _)| n == name) {
            *b = bytes.to_vec();
        } else {
            self.files.push((name.to_string(), bytes.to_vec()));
        }
        Ok(())
    }
}

#[derive(Debug)]
pub enum Error<E> {
    Core(sc98_core::Error),
    Storage(E),
    Render(sc98_pixels::view::RenderError),
    Buffer,
    InvalidParameters,
    Expression(u8),
    NoSelection,
    NoSketch,
    NoSolid,
    Unsupported,
    MeshWarnings,
}
impl<E> From<sc98_core::Error> for Error<E> {
    fn from(e: sc98_core::Error) -> Self {
        Self::Core(e)
    }
}

/// Borrowed adapter for the real core types; no self-referential feature names.
pub struct PartAdapter<'a> {
    pub part: &'a Part,
    features: Vec<model::Feature<'a>>,
    parameters: Vec<String>,
    triangles: &'a [Triangle],
    edges: &'a [model::Edge],
}
impl<'a> PartAdapter<'a> {
    pub fn new(part: &'a Part, triangles: &'a [Triangle], edges: &'a [model::Edge]) -> Self {
        let features = part
            .features()
            .iter()
            .map(|f| model::Feature {
                name: &f.name,
                kind: match f.kind {
                    K::Rectangle => model::FeatureKind::Rectangle,
                    K::Circle => model::FeatureKind::Circle,
                    K::Extrude => model::FeatureKind::Extrude,
                    K::Revolve => model::FeatureKind::Revolve,
                    K::Hole => model::FeatureKind::Hole,
                    _ => model::FeatureKind::Unsupported,
                },
            })
            .collect();
        Self {
            part,
            features,
            parameters: part.features().iter().map(|f| describe(part, f)).collect(),
            triangles,
            edges,
        }
    }
}
impl PixelPart for PartAdapter<'_> {
    fn name(&self) -> &str {
        &self.part.title
    }
    fn features(&self) -> &[model::Feature<'_>] {
        &self.features
    }
    fn parameters(&self, index: usize) -> &str {
        self.parameters.get(index).map_or("", String::as_str)
    }
    fn triangles(&self) -> &[Triangle] {
        self.triangles
    }
    fn edges(&self) -> &[model::Edge] {
        self.edges
    }
}
/// At most two decimals, like the other editions.
fn number(v: f64) -> String {
    let s = format!("{v:.2}");
    let s = s.trim_end_matches('0').trim_end_matches('.');
    if s == "-0" { "0" } else { s }.into()
}
/// A feature's dimensions in the words the Windows edition uses.
fn describe(part: &Part, f: &Feature) -> String {
    let parent = f
        .parent()
        .and_then(|n| part.features().get(n - 1))
        .map_or("", |p| p.name.as_str());
    let place = || match (f.reference > 0, f.z) {
        (true, 0.0) => format!(", on {parent}"),
        (true, z) => format!(
            ", on {parent} {}{}",
            if z > 0.0 { "+" } else { "" },
            number(z)
        ),
        (false, 0.0) => String::new(),
        (false, z) => format!(", Z {}", number(z)),
    };
    let (p1, p2) = (number(f.p1), number(f.p2));
    let (x, y) = (number(f.x), number(f.y));
    match f.kind {
        K::Rectangle => {
            let corners = if f.p3 > 0.0 {
                format!(", R{} corners", number(f.p3))
            } else {
                String::new()
            };
            format!("{p1} x {p2} mm at ({x}, {y}){corners}{}", place())
        }
        K::Circle => format!("R {p1} mm at ({x}, {y}){}", place()),
        K::Extrude => format!("{parent}, {p1} mm"),
        K::Revolve => format!("{parent}, {p1}° about Y"),
        K::Hole if f.p2 <= 0.0 => format!("D {p1} mm on {parent} top face, through all"),
        K::Hole => format!("D {p1} mm on {parent} top face, {p2} mm deep"),
        K::Foreign => "From SolidCraft. Not in SolidCraft 98.".into(),
        _ => String::new(),
    }
}
fn point(p: [f32; 3]) -> Vec3 {
    Vec3::new(p[0], p[1], p[2])
}
fn colour(c: u32) -> Color {
    Color::rgb((c >> 16) as u8, (c >> 8) as u8, c as u8)
}
fn kind_command(k: K) -> Option<Command> {
    Some(match k {
        K::Rectangle => Command::Rectangle,
        K::Circle => Command::Circle,
        K::Extrude => Command::Extrude,
        K::Revolve => Command::Revolve,
        K::Hole => Command::Hole,
        _ => return None,
    })
}
fn values(f: &Feature) -> Vec<f64> {
    match f.kind {
        K::Rectangle => vec![f.p1, f.p2, f.x, f.y, f.p3, f.reference as f64, f.z],
        K::Circle => vec![f.p1, f.x, f.y, f.reference as f64, f.z],
        K::Hole => vec![f.p1, f.p2, f.x, f.y],
        _ => vec![f.p1],
    }
}

/// Storage format for the app's framebuffer. The PC uses RGB565; small boards
/// can use RGB332 without a second framebuffer or a conversion allocation.
pub trait ScreenPixel: sc98_term::Pixel + Copy + Default {
    fn from_color(color: Color) -> Self;
    const BYTES: usize = core::mem::size_of::<Self>();
}
impl ScreenPixel for u16 {
    fn from_color(color: Color) -> Self {
        color.0
    }
}
#[derive(Clone, Copy, Default)]
pub struct Rgb332(pub u8);
impl ScreenPixel for Rgb332 {
    fn from_color(color: Color) -> Self {
        let [r, g, b] = color.channels();
        Self((r & 224) | ((g >> 3) & 28) | (b >> 6))
    }
}
impl sc98_term::Pixel for Rgb332 {
    fn rgb(self) -> sc98_term::Rgb {
        let r = self.0 >> 5;
        let g = (self.0 >> 2) & 7;
        let b = self.0 & 3;
        sc98_term::Rgb(
            (r << 5) | (r << 2) | (r >> 1),
            (g << 5) | (g << 2) | (g >> 1),
            b * 85,
        )
    }
}
struct Screen<'a, P> {
    pixels: &'a mut [P],
    width: usize,
    height: usize,
}
impl<P: ScreenPixel> Framebuffer for Screen<'_, P> {
    fn width(&self) -> usize {
        self.width
    }
    fn height(&self) -> usize {
        self.height
    }
    fn set(&mut self, x: i32, y: i32, color: Color) {
        if x >= 0 && y >= 0 && (x as usize) < self.width && (y as usize) < self.height {
            self.pixels[y as usize * self.width + x as usize] = P::from_color(color);
        }
    }
}
pub struct App<S: Storage, P: ScreenPixel = u16> {
    part: Part,
    pub ui: app::App,
    pub storage: S,
    pub quit: bool,
    pub last_command: Option<Command>,
    pixels: Vec<P>,
    triangles: Vec<Triangle>,
    edges: Vec<model::Edge>,
    order: Vec<usize>,
    dirty: bool,
    size: Size,
    drag: Option<(i32, i32, Button)>,
    pending: Option<(Feature, Option<usize>)>,
    file: Option<Command>,
    filename: String,
    path: Option<String>,
    delete: Option<usize>,
    about: Option<About>,
    saved: Option<Part>,
    prompt: Option<window::Prompt>,
    after: Option<Command>,
    request: Option<Request>,
}
impl<S: Storage, P: ScreenPixel> App<S, P> {
    pub fn new(layout: Layout, storage: S, part: Part) -> Result<Self, Error<S::Error>> {
        let mut ui = app::App::new(layout, &PartAdapter::new(&part, &[], &[]));
        ui.evaluate = |text| sc98_core::expr::evaluate(text).map_err(|e| e.code());
        let (w, h) = layout.size();
        let mut app = Self {
            part,
            ui,
            storage,
            quit: false,
            last_command: None,
            pixels: vec![P::default(); w * h],
            triangles: Vec::new(),
            edges: Vec::new(),
            order: Vec::new(),
            dirty: true,
            size: Size::default(),
            drag: None,
            pending: None,
            file: None,
            filename: String::new(),
            path: None,
            delete: None,
            about: None,
            saved: None,
            prompt: None,
            after: None,
            request: None,
        };
        app.rebuild(true)?;
        Ok(app)
    }
    pub fn sample(layout: Layout, storage: S) -> Result<Self, Error<S::Error>> {
        Self::new(
            layout,
            storage,
            Part::from_sc98(include_bytes!("../../../samples/Mounting Plate.sc98"))?.part,
        )
    }
    pub fn part(&self) -> &Part {
        &self.part
    }
    pub fn pixels(&self) -> &[P] {
        &self.pixels
    }
    pub fn memory(&self) -> (usize, usize, usize) {
        (
            self.pixels.len() * P::BYTES,
            self.triangles.len() * core::mem::size_of::<Triangle>()
                + self.edges.len() * core::mem::size_of::<model::Edge>()
                + self.order.len() * core::mem::size_of::<usize>(),
            self.part.features().len(),
        )
    }
    fn rebuild(&mut self, fit: bool) -> Result<(), Error<S::Error>> {
        self.dirty = true;
        // Drop the display cache before building/exporting a double-precision mesh.
        self.triangles = Vec::new();
        self.order = Vec::new();
        self.edges = Vec::new();
        let rebuilt = self.part.rebuild(16)?;
        self.triangles = rebuilt
            .mesh
            .triangles()
            .iter()
            .map(|t| Triangle {
                vertices: t.vertices.map(point),
                normal: point(t.normal),
                color: colour(t.colour),
                face: t.feature as u16,
            })
            .collect();
        self.edges = rebuilt
            .edges
            .iter()
            .map(|e| model::Edge {
                vertices: e.vertices.map(point),
                color: colour(e.colour),
            })
            .collect();
        self.order.resize(self.triangles.len(), 0);
        if !rebuilt.invalid_features.is_empty() {
            self.ui.status = "Some features no longer fit. Edit their numbers.";
        }
        if fit {
            self.ui.view.fit(
                self.ui.layout.viewport(),
                &PartAdapter::new(&self.part, &self.triangles, &self.edges),
            );
        }
        Ok(())
    }
    fn ui_event(&mut self, event: UiEvent) -> Action {
        if let (Some(id), UiEvent::Click { x, y }) = (self.delete, event) {
            let r = self.ui.dialog_rect();
            if Rect::new(r.x + (r.w - 75) / 2, r.y + r.h - 36, 75, 23).contains(x, y) {
                self.delete = None;
                self.ui.dialog = Dialog::None;
                if self.remove(id).is_err() {
                    self.message("Could not delete that feature.");
                }
                return Action::None;
            }
        }
        let result = self.ui.event(
            event,
            &PartAdapter::new(&self.part, &self.triangles, &self.edges),
        );
        if result == Action::None && self.ui.dialog == Dialog::None {
            self.pending = None;
            self.delete = None;
        }
        result
    }
    fn selected_solid(&self) -> Option<usize> {
        let id = self.ui.selected? + 1;
        let f = self.part.feature(id)?;
        if f.kind == K::Extrude {
            Some(id)
        } else if f.kind == K::Hole {
            f.parent()
        } else {
            None
        }
    }
    /// All entry points (menus, toolbar, keyboard) use this command dispatcher.
    pub fn command(&mut self, command: Command) -> Result<(), Error<S::Error>> {
        self.dirty = true;
        self.last_command = Some(command);
        match command {
            Command::New | Command::Close | Command::Open | Command::Exit => {
                if !self.ask_first(command) {
                    self.proceed(command)?;
                }
            }
            Command::SaveAs if self.is_windowed() => self.request_file(FileJob::Save),
            Command::Export if self.is_windowed() => self.request_file(FileJob::Export),
            Command::Save if self.is_windowed() => self.save_now(),
            Command::About if self.is_windowed() => self.show_about(),
            Command::Updates if self.is_windowed() => self.request = Some(Request::Website),
            Command::SaveAs | Command::Export => self.start_file(command),
            Command::Save => {
                if let Some(path) = self.path.clone() {
                    self.save_named(&path)?;
                } else {
                    self.start_file(Command::SaveAs);
                }
            }
            Command::Rectangle
            | Command::Circle
            | Command::Extrude
            | Command::Revolve
            | Command::Hole
            | Command::Edit => {
                let mut edit = None;
                let f = match command {
                    Command::Edit => {
                        let id = self.ui.selected.ok_or(Error::NoSelection)? + 1;
                        edit = Some(id);
                        self.part.feature(id).ok_or(Error::NoSelection)?.clone()
                    }
                    Command::Rectangle => Feature {
                        kind: K::Rectangle,
                        p1: 40.,
                        p2: 30.,
                        reference: self.selected_solid().unwrap_or(0) as i16,
                        ..Feature::default()
                    },
                    Command::Circle => Feature {
                        kind: K::Circle,
                        p1: 15.,
                        reference: self.selected_solid().unwrap_or(0) as i16,
                        ..Feature::default()
                    },
                    Command::Extrude | Command::Revolve => Feature {
                        kind: if command == Command::Extrude {
                            K::Extrude
                        } else {
                            K::Revolve
                        },
                        p1: if command == Command::Extrude {
                            20.
                        } else {
                            360.
                        },
                        reference: self.part.last_free_sketch().ok_or(Error::NoSketch)? as i16,
                        ..Feature::default()
                    },
                    _ => {
                        let id = self
                            .selected_solid()
                            .or_else(|| self.part.last_solid())
                            .ok_or(Error::NoSolid)?;
                        let sketch = self
                            .part
                            .feature(id)
                            .and_then(|f| f.parent())
                            .and_then(|id| self.part.feature(id))
                            .ok_or(Error::NoSketch)?;
                        Feature {
                            kind: K::Hole,
                            p1: 8.,
                            reference: id as i16,
                            x: sketch.x
                                + if sketch.kind == K::Rectangle {
                                    sketch.p1 / 2.
                                } else {
                                    0.
                                },
                            y: sketch.y
                                + if sketch.kind == K::Rectangle {
                                    sketch.p2 / 2.
                                } else {
                                    0.
                                },
                            ..Feature::default()
                        }
                    }
                };
                let kind = kind_command(f.kind).ok_or(Error::Unsupported)?;
                let strings: Vec<String> = values(&f).iter().map(ToString::to_string).collect();
                let fields: Vec<&str> = strings.iter().map(String::as_str).collect();
                self.ui.set_parameters(kind, &fields);
                self.pending = Some((f, edit));
            }
            Command::Delete => {
                let id = self.ui.selected.ok_or(Error::NoSelection)? + 1;
                let dependents = self.part.dependents(id)?;
                if dependents.len() > 1 && self.is_windowed() {
                    self.confirm_delete(id);
                } else if dependents.len() > 1 {
                    self.delete = Some(id);
                    self.message(
                        "Delete this feature and everything\nbuilt on it? Enter: Yes  Esc: Cancel",
                    );
                } else {
                    self.remove(id)?;
                }
            }
            Command::Undo => {
                let n = self.part.features().len();
                if n > 0 {
                    self.remove(n)?;
                }
            }
            Command::Regenerate => self.rebuild(false)?,
            Command::Floppy => self.message("There is no drive A:.\nUse File, Save As."),
            Command::Publish => self.message("The Internet is under construction."),
            Command::Cascade | Command::TileH | Command::TileV => {
                self.ui.status = "One part open. It already fits."
            }
            other => {
                self.ui.command(
                    other,
                    &PartAdapter::new(&self.part, &self.triangles, &self.edges),
                );
            }
        }
        Ok(())
    }
    /// New, Close, Open, and Exit, once nothing is left to ask.
    fn proceed(&mut self, command: Command) -> Result<(), Error<S::Error>> {
        match command {
            Command::Exit => self.quit = true,
            Command::Open if self.is_windowed() => self.request_file(FileJob::Open),
            Command::Open => self.start_file(command),
            _ => {
                self.part = Part::new("Part1");
                self.saved = self.is_windowed().then(|| self.part.clone());
                self.path = None;
                self.pending = None;
                self.delete = None;
                self.ui.selected = None;
                self.ui.dialog = Dialog::None;
                self.ui.status = "New part created.";
                self.rebuild(true)?;
            }
        }
        Ok(())
    }
    fn message(&mut self, text: &'static str) {
        self.ui.dialog = Dialog::Message;
        self.ui.message = text;
    }
    fn remove(&mut self, id: usize) -> Result<(), Error<S::Error>> {
        self.part.delete_with_dependents(id)?;
        self.ui.selected = None;
        self.rebuild(false)
    }
    fn start_file(&mut self, command: Command) {
        self.file = Some(command);
        self.filename = self
            .path
            .clone()
            .unwrap_or_else(|| format!("{}.sc98", self.part.title));
        if command == Command::Export {
            self.filename = format!("{}.stl", self.part.title);
        }
    }
    pub fn open_named(&mut self, name: &str) -> Result<(), Error<S::Error>> {
        self.dirty = true;
        let bytes = self.storage.load(name).map_err(Error::Storage)?;
        #[cfg(feature = "import")]
        if !bytes.starts_with(b"SC98") {
            let design = sc98_core::import::open(&bytes, file_stem(name))?;
            self.show_part(design.part.clone(), None)?;
            if self.is_windowed() {
                self.report_import(&design);
            }
            return Ok(());
        }
        let loaded = Part::from_sc98(&bytes)?;
        self.show_part(loaded.part, Some(name.to_string()))
    }
    fn show_part(&mut self, part: Part, path: Option<String>) -> Result<(), Error<S::Error>> {
        self.part = part;
        self.saved = self.is_windowed().then(|| self.part.clone());
        self.path = path;
        self.pending = None;
        self.delete = None;
        self.ui.selected = None;
        self.ui.status = "Part opened.";
        self.rebuild(true)
    }
    pub fn save_named(&mut self, name: &str) -> Result<(), Error<S::Error>> {
        self.dirty = true;
        // In a window the part takes its file's name, as in the Windows edition.
        let title = self.is_windowed().then(|| {
            let title = file_stem(name).chars().take(64).collect();
            core::mem::replace(&mut self.part.title, title)
        });
        if let Err(error) = self.storage.save(name, &self.part.to_sc98()) {
            if let Some(title) = title {
                self.part.title = title;
            }
            return Err(Error::Storage(error));
        }
        self.saved = self.is_windowed().then(|| self.part.clone());
        self.path = Some(name.to_string());
        self.ui.status = "Part saved.";
        Ok(())
    }
    fn export_named(&mut self, name: &str) -> Result<(), Error<S::Error>> {
        let bytes = self.export_stl()?;
        self.storage.save(name, &bytes).map_err(Error::Storage)?;
        self.ui.status = "STL exported.";
        Ok(())
    }
    pub fn export_stl(&mut self) -> Result<Vec<u8>, Error<S::Error>> {
        self.triangles = Vec::new();
        self.order = Vec::new();
        self.edges = Vec::new();
        let result = (|| {
            let mesh = self.part.mesh(64)?;
            if !mesh.warnings.is_empty() {
                return Err(Error::MeshWarnings);
            }
            Ok(mesh.to_stl(&self.part.title)?)
        })();
        self.rebuild(false)?;
        result
    }
    fn accept_parameters(&mut self, v: &[f64]) -> Result<(), Error<S::Error>> {
        let (mut f, edit) = self.pending.clone().ok_or(Error::InvalidParameters)?;
        let at = |i: usize| v.get(i).copied().unwrap_or(0.);
        f.p1 = at(0);
        match f.kind {
            K::Rectangle => {
                f.p2 = at(1);
                f.x = at(2);
                f.y = at(3);
                f.p3 = at(4);
                f.reference = at(5) as i16;
                f.z = at(6);
                if at(5) != f64::from(f.reference) {
                    return Err(Error::InvalidParameters);
                }
            }
            K::Circle => {
                f.x = at(1);
                f.y = at(2);
                f.reference = at(3) as i16;
                f.z = at(4);
                if at(3) != f64::from(f.reference) {
                    return Err(Error::InvalidParameters);
                }
            }
            K::Hole => {
                f.p2 = at(1);
                f.x = at(2);
                f.y = at(3);
            }
            _ => {}
        }
        if !v.iter().all(|n| n.is_finite())
            || (f.kind != K::Revolve && f.p1 <= 0.)
            || (f.kind == K::Rectangle && (f.p2 <= 0. || f.p3 < 0. || f.p3 * 2. > f.p1.min(f.p2)))
            || (f.kind == K::Hole && f.p2 < 0.)
            || (f.kind == K::Revolve && (f.p1 == 0. || f.p1.abs() > 360.))
        {
            return Err(Error::InvalidParameters);
        }
        if f.kind == K::Revolve {
            let sketch = f
                .parent()
                .and_then(|id| self.part.feature(id))
                .ok_or(Error::NoSketch)?;
            let (lo, hi) = if sketch.kind == K::Circle {
                (sketch.x - sketch.p1, sketch.x + sketch.p1)
            } else {
                (sketch.x, sketch.x + sketch.p1)
            };
            if lo < 0. && hi > 0. {
                return Err(Error::InvalidParameters);
            }
        }
        if f.kind == K::Hole
            && f.parent()
                .and_then(|id| self.part.feature(id))
                .is_some_and(|b| f.p2 > b.p1 + 0.000001)
        {
            return Err(Error::InvalidParameters);
        }
        // Check references and containment with exactly the core's rules before committing.
        let mut candidate = self.part.clone();
        let id = if let Some(id) = edit {
            candidate.edit_feature(id, f)?;
            id
        } else {
            candidate.add_feature(f)?
        };
        if !candidate.ref_ok(id) {
            return Err(Error::InvalidParameters);
        }
        if let Some(f) = candidate.feature(id).filter(|f| f.kind == K::Hole) {
            let overlaps = candidate.features().iter().enumerate().any(|(i, h)| {
                i + 1 != id
                    && h.kind == K::Hole
                    && h.reference == f.reference
                    && (h.x - f.x) * (h.x - f.x) + (h.y - f.y) * (h.y - f.y)
                        < ((h.p1 + f.p1) / 2. + 0.01) * ((h.p1 + f.p1) / 2. + 0.01)
            });
            if overlaps {
                return Err(Error::InvalidParameters);
            }
        }
        self.part = candidate;
        self.pending = None;
        self.ui.dialog = Dialog::None;
        self.ui.selected = Some(id - 1);
        self.ui.status = if edit.is_some() {
            "Feature changed."
        } else {
            "Feature created."
        };
        self.rebuild(edit.is_none())
    }
    fn action(&mut self, action: Action) -> Result<(), Error<S::Error>> {
        match action {
            Action::Command(c) => {
                // The pixel layer already applied view commands; only dispatch model commands again.
                self.last_command = Some(c);
                if self.is_windowed() && matches!(c, Command::About | Command::Updates) {
                    self.ui.dialog = Dialog::None;
                    return self.command(c);
                }
                if !matches!(
                    c,
                    Command::Shaded
                        | Command::Isometric
                        | Command::Fit
                        | Command::Turbo
                        | Command::Help
                        | Command::Updates
                        | Command::About
                ) {
                    self.command(c)?;
                }
            }
            Action::Parameters { values, count, .. } => self.accept_parameters(&values[..count])?,
            Action::None => {}
        }
        Ok(())
    }
    fn input(&mut self, event: Event) -> Result<(), Error<S::Error>> {
        if self.file.is_some() && !matches!(event, Event::Key(_) | Event::Size(_)) {
            return Ok(());
        }
        if let Event::Size(size) = event {
            if size.cols > 0 && size.rows > 0 {
                self.size = size;
            }
            return Ok(());
        }
        if let Event::Key(key) = event {
            if self.prompt.is_some() {
                self.prompt_key(key.key);
                return Ok(());
            }
            if key.modifiers.contains(Modifiers::CTRL) && key.key == Key::Char('q') {
                if self.is_windowed() {
                    self.run(Command::Exit);
                    return Ok(());
                }
                self.quit = true;
                return Ok(());
            }
            if self.file.is_some() {
                match key.key {
                    Key::Escape => self.file = None,
                    Key::Backspace => {
                        self.filename.pop();
                    }
                    Key::Char(c) if !c.is_control() && self.filename.len() < 240 => {
                        self.filename.push(c)
                    }
                    Key::Enter => {
                        let name = self.filename.clone();
                        let command = self.file.take();
                        match command {
                            Some(Command::Open) => self.open_named(&name)?,
                            Some(Command::Export) => self.export_named(&name)?,
                            _ => self.save_named(&name)?,
                        }
                    }
                    _ => {}
                }
                return Ok(());
            }
            if let Some(id) = self.delete {
                if key.key == Key::Enter {
                    self.delete = None;
                    self.ui.dialog = Dialog::None;
                    return self.remove(id);
                }
                if key.key == Key::Escape {
                    self.delete = None;
                }
            }
            if key.key == Key::Escape && matches!(self.ui.dialog, Dialog::Numbers(_)) {
                self.pending = None;
            }
            if self.ui.dialog == Dialog::None {
                if key.modifiers.contains(Modifiers::CTRL) {
                    if let Key::Char(c) = key.key {
                        let command = match c {
                            'n' => Some(Command::New),
                            'o' => Some(Command::Open),
                            's' => Some(Command::Save),
                            'z' => Some(Command::Undo),
                            _ => None,
                        };
                        if let Some(c) = command {
                            return self.command(c);
                        }
                    }
                }
                if key.modifiers.contains(Modifiers::ALT) {
                    if let Key::Char(c) = key.key {
                        if let Some(i) = "festvwh".chars().position(|m| m == c.to_ascii_lowercase())
                        {
                            self.ui.menu = Some(i);
                            self.ui.hot_item = 0;
                            return Ok(());
                        }
                    }
                }
            }
            if matches!(self.ui.dialog, Dialog::Numbers(_)) && key.key == Key::Enter {
                let mut v = Vec::new();
                for text in self
                    .ui
                    .parameter_texts()
                    .iter()
                    .take(self.ui.parameter_count())
                {
                    v.push(
                        sc98_core::expr::evaluate(text).map_err(|e| Error::Expression(e.code()))?,
                    );
                }
                return self.accept_parameters(&v);
            }
            let numeric = matches!(self.ui.dialog, Dialog::Numbers(_));
            let ui = match key.key {
                // Many keyboards' number pads type a comma.
                Key::Char(',') if numeric && self.is_windowed() => UiEvent::Text('.'),
                // The key above Return is the one Mac laptops have for deleting.
                Key::Backspace
                    if self.is_windowed()
                        && self.ui.dialog == Dialog::None
                        && self.ui.menu.is_none() =>
                {
                    UiEvent::Key(UiKey::Delete)
                }
                Key::Char(c) if numeric => UiEvent::Text(c),
                Key::Char('+') => UiEvent::Key(UiKey::Plus),
                Key::Char('-') => UiEvent::Key(UiKey::Minus),
                Key::Char(c) => UiEvent::Key(UiKey::Character(c)),
                Key::Escape => UiEvent::Key(UiKey::Escape),
                Key::Enter => UiEvent::Key(UiKey::Enter),
                Key::Tab => UiEvent::Key(UiKey::Tab),
                Key::Backspace => UiEvent::Key(UiKey::Backspace),
                Key::Delete => UiEvent::Key(UiKey::Delete),
                Key::Up => UiEvent::Key(UiKey::Up),
                Key::Down => UiEvent::Key(UiKey::Down),
                Key::Left if self.ui.dialog == Dialog::None && self.ui.menu.is_none() => {
                    UiEvent::Orbit { dx: -10., dy: 0. }
                }
                Key::Left => UiEvent::Key(UiKey::Left),
                Key::Right if self.ui.dialog == Dialog::None && self.ui.menu.is_none() => {
                    UiEvent::Orbit { dx: 10., dy: 0. }
                }
                Key::Right => UiEvent::Key(UiKey::Right),
                Key::Function(1) => UiEvent::Key(UiKey::F1),
                Key::Function(5) => UiEvent::Key(UiKey::F5),
                _ => return Ok(()),
            };
            let action = self.ui_event(ui);
            self.action(action)?;
        }
        if let Event::Mouse(mouse) = event {
            if matches!(mouse.kind, MouseKind::Release(_)) {
                self.drag = None;
                return Ok(());
            }
            // Match the encoder's integer aspect fit, including letterbox margins.
            let (w, h) = self.ui.layout.size();
            let w = w as u32;
            let h = h as u32;
            let cols = u32::from(self.size.cols);
            let rows = u32::from(self.size.rows) * 2;
            let (fw, fh) = if cols * h <= rows * w {
                (cols, (h * cols / w).max(1))
            } else {
                ((w * rows / h).max(1), rows)
            };
            let left = (cols - fw) / 2;
            let top = (rows - fh) / 2;
            let mx = u32::from(mouse.col);
            let my = u32::from(mouse.row) * 2 + 1;
            if mx < left || my < top || mx >= left + fw || my >= top + fh {
                return Ok(());
            }
            let x = ((mx - left) * w / fw) as i32;
            let y = ((my - top) * h / fh) as i32;
            self.mouse(mouse.kind, x, y)?;
        }
        Ok(())
    }
    /// One mouse event at a framebuffer pixel.
    fn mouse(&mut self, kind: MouseKind, x: i32, y: i32) -> Result<(), Error<S::Error>> {
        let ui = match kind {
            MouseKind::Press(b) => {
                if self.ui.layout.viewport().contains(x, y) {
                    self.drag = Some((x, y, b));
                }
                UiEvent::Click { x, y }
            }
            MouseKind::Release(_) => {
                self.drag = None;
                return Ok(());
            }
            MouseKind::Drag(_) => {
                if let Some((px, py, b)) = self.drag {
                    self.drag = Some((x, y, b));
                    let (dx, dy) = ((x - px) as f32, (y - py) as f32);
                    if b == Button::Right {
                        UiEvent::Pan { dx, dy }
                    } else {
                        UiEvent::Orbit { dx, dy }
                    }
                } else {
                    UiEvent::Hover { x, y }
                }
            }
            MouseKind::Wheel(Wheel::Up) => UiEvent::Zoom(1.1),
            MouseKind::Wheel(Wheel::Down) => UiEvent::Zoom(1. / 1.1),
            _ => return Ok(()),
        };
        let action = self.ui_event(ui);
        self.action(action)
    }
    /// Show an error in the program.
    fn fail(&mut self, error: Error<S::Error>) {
        let text = match error {
            Error::NoSketch => "Sketch a rectangle or circle first.",
            Error::NoSolid => "A hole needs an extrude's top face.",
            Error::NoSelection => "Select a feature to edit or delete.",
            Error::Expression(11) => "Run-time error '11': Division by zero",
            Error::Expression(_) => "Run-time error '13': Type mismatch",
            Error::InvalidParameters if self.is_windowed() => {
                "Those numbers do not fit this part. Check the sizes, and the number after \"On feature #\"."
            }
            Error::InvalidParameters => "Check the dimensions and feature reference.",
            Error::Storage(_) => "Could not open or save that file.",
            Error::Unsupported => "Requires SolidCraft 2000.",
            Error::MeshWarnings => "Cannot export: some bodies could not be meshed.",
            _ => "Could not complete command.",
        };
        self.dirty = true;
        self.ui.status = text;
        if let Some((f, _)) = &self.pending {
            if let Some(kind) = kind_command(f.kind) {
                self.ui.dialog = Dialog::Numbers(kind);
            }
            if self.is_windowed() {
                self.problem(text);
            }
        } else if self.is_windowed() {
            self.problem(text);
        } else {
            self.message(text);
        }
    }
    /// Apply one decoded input (or an idle tick) and draw the current framebuffer.
    /// User errors are displayed in the app; transport/storage remain host-owned.
    pub fn tick(&mut self, input: Option<Event>) -> Result<Frame<'_, P>, Error<S::Error>> {
        if let Some(event) = input {
            self.dirty = true;
            if let Err(error) = self.input(event) {
                self.fail(error);
            }
        }
        let (width, height) = self.ui.layout.size();
        if !self.dirty {
            return Frame::new(&self.pixels, width as u16, height as u16)
                .map_err(|_| Error::Buffer);
        }
        let (w, h) = self.ui.layout.size();
        let mut fb = Screen {
            pixels: &mut self.pixels,
            width: w,
            height: h,
        };
        let adapter = PartAdapter::new(&self.part, &self.triangles, &self.edges);
        self.ui
            .render(
                &mut fb,
                &adapter,
                Visibility::Painter {
                    order: &mut self.order,
                },
            )
            .map_err(Error::Render)?;
        if let Some(command) = self.file {
            let mut c = Canvas::new(&mut fb);
            let r = Rect::new((w as i32 - 300) / 2, (h as i32 - 142) / 2, 300, 142);
            widgets::window(
                &mut c,
                r,
                if command == Command::Open {
                    "Open Part"
                } else if command == Command::Export {
                    "Export for Rapid Prototyping"
                } else {
                    "Save Part"
                },
                true,
                true,
            );
            c.text(r.x + 12, r.y + 38, "File name:", Color::rgb(0, 0, 0), false);
            c.text(
                r.x + 12,
                r.y + 58,
                &self.filename,
                Color::rgb(0, 0, 0),
                false,
            );
            widgets::button(
                &mut c,
                Rect::new(r.x + 12, r.y + 104, 276, 23),
                "Enter: OK   Esc: Cancel",
                ButtonState::default(),
            );
        }
        if let Some(prompt) = &self.prompt {
            prompt.draw(&mut Canvas::new(&mut fb), (w, h));
        }
        self.dirty = false;
        Frame::new(&self.pixels, w as u16, h as u16).map_err(|_| Error::Buffer)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn timeline_words_match_the_windows_edition() {
        let mut part = Part::new("Part1");
        let mut add = |kind, reference, p1, p2, p3, z| {
            part.add_feature(Feature {
                kind,
                reference,
                p1,
                p2,
                p3,
                z,
                x: -2.5,
                ..Feature::default()
            })
            .unwrap();
        };
        add(K::Rectangle, 0, 80., 50.256, 6., 0.);
        add(K::Extrude, 1, 10., 0., 0., 0.);
        add(K::Circle, 2, 12., 0., 0., 1.5);
        add(K::Revolve, 3, 90., 0., 0., 0.);
        add(K::Hole, 2, 8., 0., 0., 0.);
        add(K::Hole, 2, 8., 4., 0., 0.);
        add(K::Circle, 0, 5., 0., 0., -3.);
        let words = PartAdapter::new(&part, &[], &[]).parameters;
        assert_eq!(
            words,
            [
                "80 x 50.26 mm at (-2.5, 0), R6 corners",
                "Sketch1, 10 mm",
                "R 12 mm at (-2.5, 0), on Extrude1 +1.5",
                "Sketch2, 90° about Y",
                "D 8 mm on Extrude1 top face, through all",
                "D 8 mm on Extrude1 top face, 4 mm deep",
                "R 5 mm at (-2.5, 0), Z -3",
            ]
        );
        assert_eq!(number(-0.001), "0");
        assert_eq!(number(100.), "100");
    }
}
