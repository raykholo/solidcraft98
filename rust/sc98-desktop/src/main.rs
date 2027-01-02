//! SolidCraft 98 in a window of its own.
#![forbid(unsafe_code)]
// Never a console window beside the program on Windows.
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]
use minifb::Window;
use sc98_app::{App, Command, FileJob, Layout, Pointer, Request};
use sc98_core::Part;
use sc98_desktop::{
    benchmark,
    canvas::Canvas,
    files::{with_ending, Disk, Folders},
    keys::{Keyboard, Queue, Typed},
    save_png, screenshot,
    steps::{self, Step},
    system::{System, MENU_ABOUT, MENU_QUIT, MENU_UPDATES},
    DesktopResult, ABOUT, RELEASES,
};
use sc98_term::Button;
use std::{
    collections::VecDeque,
    env, io,
    path::PathBuf,
    time::{Duration, Instant},
};

#[derive(Debug)]
struct Options {
    layout: Layout,
    painter: bool,
    indexed: bool,
    screenshot: Option<PathBuf>,
    benchmark: bool,
    frames: Option<usize>,
    open: Option<PathBuf>,
    steps: VecDeque<Step>,
}
fn options() -> DesktopResult<Option<Options>> {
    let mut o = Options {
        layout: Layout::Classic,
        painter: false,
        indexed: false,
        screenshot: None,
        benchmark: false,
        frames: None,
        open: None,
        steps: VecDeque::new(),
    };
    let mut args = env::args().skip(1);
    while let Some(arg) = args.next() {
        let mut value = |what: &str| {
            args.next()
                .ok_or_else(|| io::Error::other(format!("{arg} needs {what}")))
        };
        match arg.as_str() {
            "--compact" | "--320x240" => o.layout = Layout::Compact,
            "--640x480" => o.layout = Layout::Classic,
            "--painter" => o.painter = true,
            "--indexed" => o.indexed = true,
            "--benchmark" => o.benchmark = true,
            "--screenshot" => o.screenshot = Some(value("a PNG path")?.into()),
            "--frames" => o.frames = Some(value("a count")?.parse()?),
            "--play" => o.steps = steps::parse(&value("steps")?).map_err(io::Error::other)?,
            "--version" => {
                println!("SolidCraft 98 {}", ABOUT.version);
                return Ok(None);
            }
            "--help" | "-h" => {
                println!("SolidCraft 98 {}\n\nsc98-desktop [options] [part.sc98]\n\n--compact       320 x 240 screen\n--640x480       640 x 480 screen (default)\n--frames N      close the window after N frames\n--play STEPS    run steps by itself: wait MS; until FILE; key NAME; type TEXT;\n                run COMMAND; file PATH (answers the next file dialog); shot PNG\n--version       print the version\n\nWithout a window:\n--screenshot P  save a PNG of the demo part and exit\n--painter       with --screenshot: shade without a depth buffer\n--indexed       with --screenshot: 16-colour display\n--benchmark     time a 300-triangle part\n\nDrag: orbit; right drag: pan; wheel or +/-: zoom\nDouble-click a feature, or press Enter: change its numbers", ABOUT.version);
                return Ok(None);
            }
            // Older systems give every program they start a number.
            _ if arg.starts_with("-psn") => {}
            _ if !arg.starts_with('-') => o.open = Some(std::path::absolute(&arg)?),
            _ => return Err(io::Error::other(format!("Unknown option: {arg}")).into()),
        }
    }
    Ok(Some(o))
}
fn main() {
    if let Err(error) = run() {
        eprintln!("SolidCraft 98: {error}");
        std::process::exit(1);
    }
}
fn run() -> DesktopResult<()> {
    let Some(o) = options()? else {
        return Ok(());
    };
    if o.benchmark {
        for t in benchmark(120)? {
            println!(
                "300 triangles, 320x240, {:?}, {}: {:.3} ms/frame ({} frames, warm-up excluded)",
                t.style,
                if t.painter { "painter" } else { "depth" },
                t.per_frame.as_secs_f64() * 1000.,
                t.frames
            );
        }
        return Ok(());
    }
    if let Some(path) = o.screenshot {
        return screenshot(o.layout, &path, o.painter, o.indexed);
    }
    let result = Program::start(o).and_then(Program::run);
    if let Err(error) = &result {
        rfd::MessageDialog::new()
            .set_level(rfd::MessageLevel::Error)
            .set_title("SolidCraft 98")
            .set_description(format!("SolidCraft 98 had to stop. {error}"))
            .show();
    }
    result
}

fn program_error(error: impl std::fmt::Debug) -> io::Error {
    io::Error::other(format!("{error:?}"))
}
const MENU_ACTIONS: [(usize, Command); 3] = [
    (MENU_ABOUT, Command::About),
    (MENU_UPDATES, Command::Updates),
    (MENU_QUIT, Command::Exit),
];
const DOUBLE_CLICK: Duration = Duration::from_millis(450);

struct Program {
    layout: Layout,
    app: App<Disk>,
    canvas: Canvas,
    window: Window,
    system: System,
    folders: Folders,
    queue: Queue,
    keyboard: Keyboard,
    title: String,
    /// The unsaved part as last written to the settings folder.
    kept: Option<Part>,
    /// Where the last file dialog ended.
    folder: Option<PathBuf>,
    /// The folder for parts could not be made, and the person knows.
    folder_trouble: bool,
    answers: VecDeque<PathBuf>,
    steps: VecDeque<Step>,
    step_since: Instant,
    frames: Option<usize>,
    left: bool,
    right: bool,
    active: bool,
    pointer: (i32, i32),
    last_press: Option<(Instant, i32, i32)>,
}
impl Program {
    fn start(o: Options) -> DesktopResult<Self> {
        let folders = Folders::of_this_user();
        let mut app: App<Disk> = App::sample(o.layout, Disk).map_err(program_error)?;
        app.windowed(ABOUT);
        if let Some(part) = folders.load_unsaved() {
            if !app.recover(&part) {
                folders.forget_unsaved();
            }
        }
        if let Some(path) = &o.open {
            // With unsaved work on screen, that comes first.
            if !app.modified() {
                app.file_chosen(FileJob::Open, Some(&path.to_string_lossy()));
            }
        }
        let title = window_title(&app);
        let (window, system) = System::open(&title, o.layout, folders.load_place())?;
        let mut program = Self {
            layout: o.layout,
            canvas: Canvas::new(o.layout),
            app,
            window,
            system,
            folders,
            queue: Queue::default(),
            keyboard: Keyboard::default(),
            title,
            kept: None,
            folder: None,
            folder_trouble: false,
            answers: VecDeque::new(),
            steps: o.steps,
            step_since: Instant::now(),
            frames: o.frames,
            left: false,
            right: false,
            active: true,
            pointer: (-1, -1),
            last_press: None,
        };
        program.dress_window();
        program.system.add_menu(&mut program.window);
        Ok(program)
    }
    fn dress_window(&mut self) {
        self.window.set_input_callback(Box::new(self.queue.clone()));
        self.window.set_target_fps(250);
    }
    fn run(mut self) -> DesktopResult<()> {
        // The window keeps a pointer to itself from one update to the next, so
        // it must not move from here on.
        loop {
            self.show()?;
            self.system.updated();
            self.read_keys();
            self.read_pointer();
            while let Some(id) = self.window.is_menu_pressed() {
                if let Some((_, command)) = MENU_ACTIONS.iter().find(|a| a.0 == id) {
                    self.app.run(*command);
                } else {
                    break;
                }
            }
            self.play()?;
            if !self.left {
                if let Some(request) = self.app.take_request() {
                    self.answer(request);
                }
            }
            if !self.app.quit && self.system.close_pressed(&self.window) {
                self.app.run(Command::Exit);
                if !self.app.quit {
                    self.show_again()?;
                }
            }
            if let Some(frames) = &mut self.frames {
                *frames = frames.saturating_sub(1);
                self.app.quit |= *frames == 0;
            }
            if self.app.quit {
                break;
            }
        }
        if let Some(place) = self.system.place(&self.window) {
            // Not remembering the window is no reason to keep the program open.
            let _ = self.folders.save_place(place);
        }
        self.folders.forget_unsaved();
        Ok(())
    }
    /// Draw what changed, and let the window handle its events.
    fn show(&mut self) -> DesktopResult<()> {
        let mut redraw = self.canvas.resize(self.system.size(&self.window));
        if self.app.needs_draw() {
            self.app.tick(None).map_err(program_error)?;
            self.keep_unsaved();
            let title = window_title(&self.app);
            if title != self.title {
                self.window.set_title(&title);
                self.title = title;
            }
            self.system.set_edited(self.app.modified());
            redraw = true;
        }
        if redraw {
            self.canvas.draw(self.app.pixels());
        }
        let (width, height) = self.canvas.size();
        self.window
            .update_with_buffer(&self.canvas.pixels, width, height)?;
        Ok(())
    }
    fn keep_unsaved(&mut self) {
        if !self.app.modified() {
            if self.kept.take().is_some() {
                self.folders.forget_unsaved();
            }
        } else if self.kept.as_ref() != Some(self.app.part()) {
            let _ = self.folders.keep_unsaved(&self.app.part().to_sc98());
            self.kept = Some(self.app.part().clone());
        }
    }
    fn read_keys(&mut self) {
        let active = self.system.active(&mut self.window);
        if active != self.active {
            self.active = active;
            self.window.set_target_fps(if active { 250 } else { 30 });
        }
        let inputs = self.queue.take();
        if !active {
            self.keyboard.release_all();
        } else if inputs.is_empty() {
            if let Some(real) = self.system.held() {
                self.keyboard.agree(real);
            }
        }
        for input in inputs {
            if let Some(typed) = self.keyboard.feed(input) {
                self.typed(typed);
            }
        }
    }
    fn typed(&mut self, typed: Typed) {
        match typed {
            Typed::Event(event) => {
                // Errors are shown by the program itself; drawing comes later.
                let _ = self.app.tick(Some(event));
            }
            Typed::Run(command) => self.app.run(command),
            Typed::Minimise => self.system.minimise(),
        }
    }
    fn read_pointer(&mut self) {
        let was_left = self.left;
        let was_right = self.right;
        (self.left, self.right) = self.system.buttons(&self.window);
        let released = self.system.released();
        let Some((px, py)) = self.system.pointer(&self.window) else {
            return;
        };
        let (width, height) = self.canvas.size();
        let inside = (0. ..width as f32).contains(&px) && (0. ..height as f32).contains(&py);
        let at = self.canvas.point(px, py);
        if at != self.pointer && (inside || was_left || was_right) {
            self.pointer = at;
            self.app.pointer(Pointer::Move { x: at.0, y: at.1 });
        }
        // A tap can come and go between two looks at the button.
        let tapped = released && !was_left && !self.left && self.active;
        if inside && (tapped || (self.left && !was_left)) {
            self.press(Button::Left, at);
        }
        if inside && self.right && !was_right {
            self.press(Button::Right, at);
        }
        if tapped || (was_left && !self.left) || (was_right && !self.right) {
            self.app.pointer(Pointer::Release);
        }
        if let Some((_, dy)) = self.window.get_scroll_wheel().filter(|_| inside) {
            self.app
                .pointer(Pointer::Zoom(libm::powf(1.1, dy.clamp(-3., 3.))));
        }
    }
    fn press(&mut self, button: Button, (x, y): (i32, i32)) {
        let now = Instant::now();
        let double = button == Button::Left
            && self.last_press.take().is_some_and(|(then, lx, ly)| {
                now - then < DOUBLE_CLICK && (x - lx).abs() <= 2 && (y - ly).abs() <= 2
            });
        if button == Button::Left && !double {
            self.last_press = Some((now, x, y));
        }
        self.app.pointer(Pointer::Press {
            x,
            y,
            button,
            double,
        });
    }
    /// Do what only the system can: its file dialogs, and the browser.
    fn answer(&mut self, request: Request) {
        let (job, name) = match request {
            Request::Website => {
                if let Err(error) = System::browse(RELEASES) {
                    self.app.problem(&format!(
                        "The browser did not open: {error}.\n\nThe newest version is at\n{RELEASES}"
                    ));
                }
                return;
            }
            Request::File { job, name } => (job, name),
        };
        if let Some(path) = self.answers.pop_front() {
            self.app.file_chosen(job, Some(&path.to_string_lossy()));
            return;
        }
        let mut folder = self.folder.clone().filter(|f| f.is_dir());
        if folder.is_none() {
            match self.folders.parts() {
                Ok(parts) => folder = Some(parts.to_path_buf()),
                Err(text) if !self.folder_trouble => {
                    self.folder_trouble = true;
                    self.app.file_trouble(job, &text);
                    return;
                }
                Err(_) => {}
            }
        }
        let chosen = self.file_dialog(job, name, folder);
        // Keys and buttons let go in the dialog were not reported here.
        self.keyboard.release_all();
        self.queue.take();
        self.left = false;
        self.right = false;
        if let Some(path) = &chosen {
            self.folder = path.parent().map(PathBuf::from);
        }
        let chosen = chosen.map(|p| p.to_string_lossy().into_owned());
        self.app.file_chosen(job, chosen.as_deref());
    }
    fn file_dialog(
        &self,
        job: FileJob,
        mut name: String,
        mut folder: Option<PathBuf>,
    ) -> Option<PathBuf> {
        loop {
            let mut dialog = rfd::FileDialog::new()
                .set_parent(&self.window)
                .set_file_name(name.as_str());
            dialog = match job {
                FileJob::Open => dialog.set_title("Open Part").add_filter(
                    "SolidCraft 98 parts and SolidCraft designs",
                    &["sc98", "solidcraft"],
                ),
                FileJob::Save => dialog
                    .set_title("Save Part")
                    .add_filter("SolidCraft 98 part", &["sc98"]),
                FileJob::Export => dialog
                    .set_title("Export for Rapid Prototyping")
                    .add_filter("STL for 3D printing", &["stl"]),
            };
            if let Some(folder) = &folder {
                dialog = dialog.set_directory(folder);
            }
            if job == FileJob::Open {
                return dialog.pick_file();
            }
            let chosen = dialog.save_file()?;
            let path = with_ending(chosen.clone(), job);
            if path == chosen || !path.exists() {
                return Some(path);
            }
            // The dialog asked about replacing another name: ask again with this one.
            name = path.file_name()?.to_string_lossy().into_owned();
            folder = path.parent().map(PathBuf::from);
        }
    }
    /// The close button was pressed, and there is a question to answer first.
    fn show_again(&mut self) -> DesktopResult<()> {
        if !self.system.show_again() {
            let place = self.system.place(&self.window);
            (self.window, self.system) = System::open(&self.title, self.layout, place)?;
            self.dress_window();
        }
        self.keyboard.release_all();
        Ok(())
    }
    fn play(&mut self) -> DesktopResult<()> {
        let done = match self.steps.front() {
            None => return Ok(()),
            Some(Step::Wait(time)) => self.step_since.elapsed() >= *time,
            Some(Step::Until(path)) => path.exists(),
            Some(_) => !self.app.needs_draw(),
        };
        if !done {
            return Ok(());
        }
        match self.steps.pop_front() {
            Some(Step::Do(typed)) => self.typed(typed),
            Some(Step::File(path)) => self.answers.push_back(path),
            Some(Step::Shot(path)) => {
                let (w, h) = self.layout.size();
                save_png(&path, w, h, self.app.pixels())?;
            }
            _ => {}
        }
        self.step_since = Instant::now();
        Ok(())
    }
}
fn window_title(app: &App<Disk>) -> String {
    // The Mac marks unsaved work in the close button.
    let mark = if app.modified() && !cfg!(target_os = "macos") {
        " *"
    } else {
        ""
    };
    format!("{}{mark} - SolidCraft 98", app.part().title)
}
