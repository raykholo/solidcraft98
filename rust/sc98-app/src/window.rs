//! What the program does differently in a window of its own: the system's file
//! dialogs, a question before unsaved changes are lost, and errors that name
//! the file and offer a way on. Terminals and boards never switch this on.
use super::*;
use sc98_pixels::{
    draw::{caption_width, text_width},
    widgets::MessageKind,
};

/// Facts about this build, for Help > About.
#[derive(Clone, Copy, Debug)]
pub struct About {
    pub version: &'static str,
    /// The whole LICENSE file.
    pub license: &'static str,
    /// The whole NOTICE file.
    pub notice: &'static str,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FileJob {
    Open,
    Save,
    Export,
}

/// Something only the host can do.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Request {
    /// Ask for a file with the system's dialog, then call [`App::file_chosen`].
    /// `name` is the suggested file name, or empty.
    File { job: FileJob, name: String },
    /// Open the download page in the browser.
    Website,
}

/// A pointer event in framebuffer pixels.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Pointer {
    Move {
        x: i32,
        y: i32,
    },
    Press {
        x: i32,
        y: i32,
        button: Button,
        double: bool,
    },
    Release,
    Zoom(f32),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Reply {
    Close,
    SaveFirst,
    Discard,
    Cancel,
    Again(FileJob),
    Delete(usize),
    About,
    License,
    Credits,
}

pub(crate) struct Prompt {
    title: &'static str,
    lines: Vec<String>,
    kind: MessageKind,
    buttons: Vec<(&'static str, Reply)>,
    focus: usize,
    escape: Reply,
    width: i32,
}

const LINE: i32 = 13;
impl Prompt {
    fn new(kind: MessageKind, text: &str, buttons: &[(&'static str, Reply)]) -> Self {
        Self::sized(kind, text, buttons, 380)
    }
    fn sized(kind: MessageKind, text: &str, buttons: &[(&'static str, Reply)], width: i32) -> Self {
        Self {
            title: "SolidCraft 98",
            lines: wrap(text, width - 58 - 16),
            kind,
            buttons: buttons.to_vec(),
            focus: 0,
            escape: buttons.last().map_or(Reply::Close, |b| b.1),
            width,
        }
    }
    pub(crate) fn rect(&self, screen: (usize, usize)) -> Rect {
        let h = 38 + (self.lines.len() as i32 * LINE).max(34) + 14 + 23 + 14;
        Rect::new(
            (screen.0 as i32 - self.width) / 2,
            (screen.1 as i32 - h) / 2,
            self.width,
            h,
        )
    }
    fn button_rect(&self, r: Rect, index: usize) -> Rect {
        let width = |label| (caption_width(label) + 24).max(75);
        let total: i32 = self.buttons.iter().map(|b| width(b.0) + 8).sum::<i32>() - 8;
        let before: i32 = self.buttons[..index].iter().map(|b| width(b.0) + 8).sum();
        Rect::new(
            r.x + (r.w - total) / 2 + before,
            r.y + r.h - 37,
            width(self.buttons[index].0),
            23,
        )
    }
    pub(crate) fn draw<F: Framebuffer>(&self, c: &mut Canvas<'_, F>, screen: (usize, usize)) {
        let r = self.rect(screen);
        widgets::window(c, r, self.title, true, false);
        widgets::message_icon(c, r.x + 16, r.y + 38, self.kind);
        for (i, line) in self.lines.iter().enumerate() {
            c.text(
                r.x + 58,
                r.y + 38 + i as i32 * LINE,
                line,
                Color::rgb(0, 0, 0),
                false,
            );
        }
        for (i, (label, _)) in self.buttons.iter().enumerate() {
            let on = i == self.focus;
            widgets::button(
                c,
                self.button_rect(r, i),
                label,
                ButtonState {
                    default: on,
                    focused: on,
                    ..ButtonState::default()
                },
            );
        }
    }
    fn key(&mut self, key: Key) -> Option<Reply> {
        let n = self.buttons.len();
        match key {
            Key::Enter | Key::Char(' ') => return Some(self.buttons[self.focus].1),
            Key::Escape => return Some(self.escape),
            Key::Tab | Key::Right => self.focus = (self.focus + 1) % n,
            Key::Left => self.focus = (self.focus + n - 1) % n,
            Key::Char(c) => {
                return self
                    .buttons
                    .iter()
                    .find(|(label, _)| {
                        label
                            .split('&')
                            .nth(1)
                            .and_then(|rest| rest.chars().next())
                            .is_some_and(|m| m.eq_ignore_ascii_case(&c))
                    })
                    .map(|b| b.1)
            }
            _ => {}
        }
        None
    }
    fn click(&self, screen: (usize, usize), x: i32, y: i32) -> Option<Reply> {
        let r = self.rect(screen);
        if Rect::new(r.x + r.w - 21, r.y + 5, 16, 14).contains(x, y) {
            return Some(self.escape);
        }
        (0..self.buttons.len())
            .find(|&i| self.button_rect(r, i).contains(x, y))
            .map(|i| self.buttons[i].1)
    }
}

/// Break text at spaces; a word wider than the line (a long path) is broken
/// wherever it has to be.
fn wrap(text: &str, width: i32) -> Vec<String> {
    let mut lines = Vec::new();
    for paragraph in text.split('\n') {
        let mut line = String::new();
        for word in paragraph.split(' ') {
            let longer = if line.is_empty() {
                word.to_string()
            } else {
                format!("{line} {word}")
            };
            if text_width(&longer, false) <= width {
                line = longer;
                continue;
            }
            if !line.is_empty() {
                lines.push(core::mem::take(&mut line));
            }
            for letter in word.chars() {
                line.push(letter);
                if text_width(&line, false) > width {
                    line.pop();
                    lines.push(core::mem::take(&mut line));
                    line.push(letter);
                }
            }
        }
        lines.push(line);
    }
    lines
}

/// Join the lines of a text file into paragraphs, for a box of another width.
fn paragraphs(text: &str) -> String {
    let mut out = String::new();
    for block in text.trim().split("\n\n") {
        if !out.is_empty() {
            out.push_str("\n\n");
        }
        out.push_str(&block.split_whitespace().collect::<Vec<_>>().join(" "));
    }
    out
}

/// The paragraphs of NOTICE about this program. The others are about the
/// compilers of the other editions.
fn credits(notice: &str) -> String {
    notice
        .split("\n\n")
        .filter(|p| p.starts_with("SolidCraft 98") || p.starts_with("The desktop app"))
        .collect::<Vec<_>>()
        .join("\n\n")
}

/// The last part of a path: `/a/b/Plate.sc98` gives `Plate.sc98`.
pub fn file_name(path: &str) -> &str {
    path.rsplit(['/', '\\']).next().unwrap_or(path)
}
/// A file's name without its folder and ending.
pub fn file_stem(path: &str) -> &str {
    let name = file_name(path);
    match name.rfind('.') {
        Some(at) if at > 0 => &name[..at],
        _ => name,
    }
}

const SAVE_ELSEWHERE: &str = "&Save Somewhere Else...";
const EXPORT_ELSEWHERE: &str = "&Export Somewhere Else...";
const OPEN_ANOTHER: &str = "&Open Another...";

impl<S: Storage, P: ScreenPixel> App<S, P> {
    /// Switch to a window's behaviour. The part shown now counts as saved.
    pub fn windowed(&mut self, about: About) {
        self.about = Some(about);
        self.saved = Some(self.part.clone());
        self.ui.select_fields = true;
        self.dirty = true;
    }
    pub(crate) fn is_windowed(&self) -> bool {
        self.about.is_some()
    }
    /// Would closing now lose work?
    pub fn modified(&self) -> bool {
        self.is_windowed() && self.saved.as_ref() != Some(&self.part)
    }
    /// The file the part was opened from or saved to.
    pub fn path(&self) -> Option<&str> {
        self.path.as_deref()
    }
    /// The next tick will change the picture.
    pub fn needs_draw(&self) -> bool {
        self.dirty
    }
    pub fn take_request(&mut self) -> Option<Request> {
        self.request.take()
    }
    /// The question or message on screen, as text.
    pub fn prompt_text(&self) -> Option<String> {
        self.prompt.as_ref().map(|p| p.lines.join("\n"))
    }
    /// The labels of its buttons.
    pub fn prompt_buttons(&self) -> Vec<String> {
        self.prompt.as_ref().map_or_else(Vec::new, |p| {
            p.buttons.iter().map(|b| b.0.replace('&', "")).collect()
        })
    }
    /// Show a part that was kept from a session that ended without saving.
    pub fn recover(&mut self, bytes: &[u8]) -> bool {
        let Ok(loaded) = Part::from_sc98(bytes) else {
            return false;
        };
        self.part = loaded.part;
        self.path = None;
        self.saved = None;
        let shown = self.rebuild(true).is_ok();
        self.ui.status = "Your unsaved part is back. Save it to keep it.";
        shown
    }
    /// Run a command from outside the drawn menus: a shortcut, the system's own
    /// menu, or the window's close button. Errors are shown, never returned.
    pub fn run(&mut self, command: Command) {
        if command == Command::Exit && self.is_windowed() {
            if self.prompt.is_some() && self.after == Some(Command::Exit) {
                return; // The question is already on screen.
            }
            self.prompt = None;
            self.pending = None;
            self.ui.dialog = Dialog::None;
        } else if self.prompt.is_some() || self.file.is_some() || self.ui.dialog != Dialog::None {
            return;
        }
        self.ui.menu = None;
        self.dirty = true;
        if let Err(error) = self.command(command) {
            self.fail(error);
        }
    }
    /// A pointer event with the exact pixel, for hosts that know it.
    pub fn pointer(&mut self, event: Pointer) {
        if event == Pointer::Release {
            self.drag = None;
            return;
        }
        self.dirty = true;
        if self.file.is_some() {
            return;
        }
        if self.prompt.is_some() {
            if let Pointer::Press {
                x,
                y,
                button: Button::Left,
                ..
            } = event
            {
                let reply = self
                    .prompt
                    .as_ref()
                    .and_then(|p| p.click(self.ui.layout.size(), x, y));
                if let Some(reply) = reply {
                    self.reply(reply);
                }
            }
            return;
        }
        let result = match event {
            Pointer::Release => Ok(()),
            Pointer::Move { x, y } => self.mouse(MouseKind::Drag(None), x, y),
            Pointer::Press { x, y, button, .. } if button != Button::Left => {
                if self.ui.layout.viewport().contains(x, y) {
                    self.drag = Some((x, y, button));
                }
                Ok(())
            }
            Pointer::Press { x, y, double, .. } => {
                let menu = self.ui.menu.is_some();
                let numbers = matches!(self.ui.dialog, Dialog::Numbers(_));
                if numbers {
                    self.ui.status = "Ready";
                }
                let row = self.ui.layout.tree_rect().contains(x, y)
                    || self.ui.layout.timeline_rect().contains(x, y);
                let result = self.mouse(MouseKind::Press(Button::Left), x, y);
                if let Some(command) = (!menu && self.ui.dialog == Dialog::None)
                    .then(|| self.part_window_button(x, y))
                    .flatten()
                {
                    self.run(command);
                    return;
                }
                if numbers && self.ui.status.starts_with("Run-time error") {
                    // OK was clicked on a number that is not one.
                    self.problem(self.ui.status);
                    return;
                }
                if double
                    && row
                    && !menu
                    && result.is_ok()
                    && self.ui.dialog == Dialog::None
                    && self.ui.selected.is_some()
                {
                    self.command(Command::Edit)
                } else {
                    result
                }
            }
            Pointer::Zoom(factor) => {
                let action = self.ui_event(UiEvent::Zoom(factor));
                self.action(action)
            }
        };
        if let Err(error) = result {
            self.fail(error);
        }
    }
    /// The buttons in the part window's title bar. There is one part, and it
    /// already has all the room, so only the close button changes something.
    fn part_window_button(&self, x: i32, y: i32) -> Option<Command> {
        if self.ui.layout != Layout::Classic || !(78..92).contains(&y) {
            return None;
        }
        match x {
            615..=630 => Some(Command::Close),
            581..=612 => Some(Command::Cascade),
            _ => None,
        }
    }
    /// The answer to [`Request::File`]: a name the storage understands, or
    /// `None` when the dialog was cancelled.
    pub fn file_chosen(&mut self, job: FileJob, name: Option<&str>) {
        self.dirty = true;
        let Some(name) = name else {
            self.after = None;
            return;
        };
        let result = match job {
            FileJob::Open => self.open_named(name),
            FileJob::Save => self.save_named(name),
            FileJob::Export => self.export_named(name),
        };
        match result {
            Ok(()) => {
                if job == FileJob::Save {
                    if let Some(command) = self.after.take() {
                        if let Err(error) = self.proceed(command) {
                            self.fail(error);
                        }
                    }
                }
            }
            Err(error) => self.file_failed(job, name, error),
        }
    }
    fn file_failed(&mut self, job: FileJob, name: &str, error: Error<S::Error>) {
        let file = file_name(name);
        let text = match &error {
            Error::Storage(e) => self
                .storage
                .explain(job, name, e)
                .unwrap_or_else(|| match job {
                    FileJob::Open => format!("\"{file}\" could not be opened."),
                    _ => format!("\"{file}\" could not be saved."),
                }),
            Error::Core(e) if job == FileJob::Open => {
                format!("\"{file}\" could not be opened.\n\n{e}")
            }
            Error::Core(e) => {
                // Another folder would not help: the part itself is the reason.
                let text = format!("\"{file}\" was not written.\n\n{e}");
                return self.problem(&text);
            }
            Error::MeshWarnings => {
                return self.problem(
                    "This part was not exported: some of its bodies do not close. Check the newest features, and try again.",
                )
            }
            _ => return self.fail(error),
        };
        self.file_trouble(job, &text);
    }
    /// Something is wrong with a file or folder: say what, and offer another.
    pub fn file_trouble(&mut self, job: FileJob, text: &str) {
        let label = match job {
            FileJob::Open => OPEN_ANOTHER,
            FileJob::Save => SAVE_ELSEWHERE,
            FileJob::Export => EXPORT_ELSEWHERE,
        };
        self.ask(Prompt::new(
            MessageKind::Warning,
            text,
            &[(label, Reply::Again(job)), ("Cancel", Reply::Cancel)],
        ));
    }
    /// Show a message with an OK button.
    pub fn problem(&mut self, text: &str) {
        self.ask(Prompt::new(
            MessageKind::Warning,
            text,
            &[("OK", Reply::Close)],
        ));
    }
    pub(crate) fn confirm_delete(&mut self, id: usize) {
        let text = format!(
            "Other features are built on \"{}\". Delete it and everything built on it?",
            self.part.feature_name(id)
        );
        self.ask(Prompt::new(
            MessageKind::Question,
            &text,
            &[("&Delete", Reply::Delete(id)), ("Cancel", Reply::Close)],
        ));
    }
    /// True when the command has to wait for an answer about unsaved changes.
    pub(crate) fn ask_first(&mut self, command: Command) -> bool {
        if !self.modified() {
            return false;
        }
        let text = format!(
            "\"{}\" has changes that are not saved.\n\nSave them first?",
            self.part.title
        );
        self.after = Some(command);
        self.ask(Prompt::new(
            MessageKind::Question,
            &text,
            &[
                ("&Save", Reply::SaveFirst),
                ("&Don't Save", Reply::Discard),
                ("Cancel", Reply::Cancel),
            ],
        ));
        true
    }
    pub(crate) fn request_file(&mut self, job: FileJob) {
        let name = match job {
            FileJob::Open => String::new(),
            FileJob::Save => match &self.path {
                Some(path) => file_name(path).to_string(),
                None => format!("{}.sc98", self.part.title),
            },
            FileJob::Export => format!("{}.stl", self.part.title),
        };
        self.request = Some(Request::File { job, name });
    }
    pub(crate) fn show_about(&mut self) {
        let Some(about) = self.about else { return };
        let holder = about
            .license
            .lines()
            .find(|l| l.starts_with("Copyright"))
            .unwrap_or_default();
        let parody = paragraphs(
            about
                .notice
                .split("\n\n")
                .find(|p| p.contains("is a parody"))
                .unwrap_or_default(),
        );
        let text = format!(
            "SolidCraft 98\nVersion {}\n\n{holder}.\nMIT License.\n\nNothing leaves your computer.\n\n{}, and it shares no code with it.",
            about.version,
            parody.trim_end_matches('.')
        );
        let mut prompt = Prompt::sized(
            MessageKind::Info,
            &text,
            &[
                ("OK", Reply::Close),
                ("&License...", Reply::License),
                ("&Credits...", Reply::Credits),
            ],
            420,
        );
        prompt.title = "About SolidCraft 98";
        prompt.escape = Reply::Close;
        self.ask(prompt);
    }
    fn show_document(&mut self, title: &'static str, text: &str) {
        let mut prompt = Prompt::sized(
            MessageKind::Info,
            &paragraphs(text),
            &[("&Back", Reply::About), ("Close", Reply::Close)],
            620,
        );
        prompt.title = title;
        self.ask(prompt);
    }
    fn ask(&mut self, prompt: Prompt) {
        self.drag = None;
        self.ui.menu = None;
        self.prompt = Some(prompt);
        self.dirty = true;
    }
    pub(crate) fn prompt_key(&mut self, key: Key) {
        if let Some(reply) = self.prompt.as_mut().and_then(|p| p.key(key)) {
            self.reply(reply);
        }
    }
    fn reply(&mut self, reply: Reply) {
        self.prompt = None;
        self.dirty = true;
        let result = match reply {
            Reply::Close => Ok(()),
            Reply::Cancel => {
                self.after = None;
                Ok(())
            }
            Reply::SaveFirst => {
                self.save_now();
                Ok(())
            }
            Reply::Discard => match self.after.take() {
                Some(command) => self.proceed(command),
                None => Ok(()),
            },
            Reply::Again(job) => {
                self.request_file(job);
                Ok(())
            }
            Reply::Delete(id) => self.remove(id),
            Reply::About => {
                self.show_about();
                Ok(())
            }
            Reply::License => {
                let text = self.about.map_or("", |a| a.license);
                self.show_document("License", text);
                Ok(())
            }
            Reply::Credits => {
                let text = self.about.map_or("", |a| a.notice);
                self.show_document("Credits", &credits(text));
                Ok(())
            }
        };
        if let Err(error) = result {
            self.fail(error);
        }
    }
    /// Save to the part's file, or ask for one.
    pub(crate) fn save_now(&mut self) {
        match self.path.clone() {
            Some(path) => self.file_chosen(FileJob::Save, Some(&path)),
            None => self.request_file(FileJob::Save),
        }
    }
    /// Say which features of an imported design were left out.
    #[cfg(feature = "import")]
    pub(crate) fn report_import(&mut self, design: &sc98_core::import::ImportedPart) {
        if design.notices.is_empty() && !design.full {
            return;
        }
        let mut text = String::from("These features require SolidCraft 2000 and were left out:\n");
        for notice in design.notices.iter().take(8) {
            text.push_str("\n- ");
            text.push_str(if notice.name.is_empty() {
                &notice.kind
            } else {
                &notice.name
            });
            if !notice.reason.is_empty() {
                text.push_str(": ");
                text.push_str(&notice.reason);
            }
        }
        if design.notices.len() > 8 {
            text.push_str(&format!("\n- and {} more", design.notices.len() - 8));
        }
        if design.full {
            text.push_str("\n\nA part can have 64 features. The rest were left out.");
        }
        text.push_str("\n\nThe design itself was not changed.");
        self.ask(Prompt::new(
            MessageKind::Info,
            &text,
            &[("OK", Reply::Close)],
        ));
    }
}
