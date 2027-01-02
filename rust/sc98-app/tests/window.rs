//! The window's own behaviour: nothing is lost without a question, errors name
//! the file, and the pointer is exact to the pixel.
use sc98_app::{About, App, Command, FileJob, Layout, Pointer, RamStorage, Request, Storage};
use sc98_term::{Button, Event, Key, KeyEvent, Modifiers};

/// A disk whose folder can disappear.
struct Disk {
    files: RamStorage,
    gone: bool,
}
impl Storage for Disk {
    type Error = &'static str;
    fn load(&mut self, name: &str) -> Result<Vec<u8>, Self::Error> {
        self.files.load(name).map_err(|_| "missing")
    }
    fn save(&mut self, name: &str, bytes: &[u8]) -> Result<(), Self::Error> {
        if self.gone {
            return Err("gone");
        }
        self.files.save(name, bytes).map_err(|_| "full")
    }
    fn explain(&self, _: FileJob, name: &str, error: &Self::Error) -> Option<String> {
        Some(format!("{name}: {error}"))
    }
}
const ABOUT: About = About {
    version: "1.4.0",
    license: include_str!("../../../LICENSE"),
    notice: include_str!("../../../NOTICE"),
};
fn app() -> App<Disk> {
    let disk = Disk {
        files: RamStorage::new(1_000_000),
        gone: false,
    };
    let mut app = App::sample(Layout::Classic, disk).unwrap();
    app.windowed(ABOUT);
    app
}
fn press(app: &mut App<Disk>, key: Key) {
    app.tick(Some(Event::Key(KeyEvent {
        key,
        modifiers: Modifiers::default(),
    })))
    .unwrap();
}
fn change(app: &mut App<Disk>) {
    press(app, Key::Char('r'));
    press(app, Key::Enter);
    assert!(app.modified());
}
fn save_request(app: &mut App<Disk>) -> String {
    match app.take_request() {
        Some(Request::File {
            job: FileJob::Save,
            name,
        }) => name,
        other => panic!("no save request: {other:?}"),
    }
}

#[test]
fn an_unchanged_part_closes_at_once() {
    let mut app = app();
    assert!(!app.modified());
    app.run(Command::Exit);
    assert!(app.quit);
}

#[test]
fn closing_with_changes_asks_and_cancel_keeps_the_part() {
    let mut app = app();
    change(&mut app);
    app.run(Command::Exit);
    assert!(!app.quit);
    assert!(app.prompt_text().unwrap().contains("Mounting Plate"));
    assert_eq!(app.prompt_buttons(), ["Save", "Don't Save", "Cancel"]);
    press(&mut app, Key::Escape);
    assert!(!app.quit && app.prompt_text().is_none() && app.modified());
    // Closing the window again while the question is open keeps the question.
    app.run(Command::Exit);
    app.run(Command::Exit);
    assert!(app.prompt_text().is_some());
    press(&mut app, Key::Char('d'));
    assert!(app.quit);
}

#[test]
fn save_first_then_the_command_that_asked() {
    let mut app = app();
    change(&mut app);
    app.run(Command::New);
    press(&mut app, Key::Enter);
    assert_eq!(save_request(&mut app), "Mounting Plate.sc98");
    app.file_chosen(FileJob::Save, Some("/parts/Bracket.sc98"));
    assert_eq!(app.part().title, "Part1");
    assert!(!app.modified() && app.path().is_none());
    app.file_chosen(FileJob::Open, Some("/parts/Bracket.sc98"));
    assert_eq!(app.part().title, "Bracket");
    assert_eq!(app.path(), Some("/parts/Bracket.sc98"));
}

#[test]
fn cancelling_the_save_dialog_forgets_the_command() {
    let mut app = app();
    change(&mut app);
    app.run(Command::Exit);
    press(&mut app, Key::Char('s'));
    save_request(&mut app);
    app.file_chosen(FileJob::Save, None);
    assert!(!app.quit && app.modified());
    app.run(Command::Save);
    save_request(&mut app);
    app.file_chosen(FileJob::Save, Some("/parts/a.sc98"));
    assert!(!app.quit && !app.modified());
}

#[test]
fn open_asks_before_replacing_changes() {
    let mut app = app();
    change(&mut app);
    app.run(Command::Open);
    assert!(app.take_request().is_none());
    press(&mut app, Key::Char('d'));
    assert!(matches!(
        app.take_request(),
        Some(Request::File {
            job: FileJob::Open,
            ..
        })
    ));
}

#[test]
fn a_failed_save_names_the_reason_and_offers_another_folder() {
    let mut app = app();
    change(&mut app);
    app.file_chosen(FileJob::Save, Some("/gone/Bracket.sc98"));
    change(&mut app);
    app.storage.gone = true;
    app.run(Command::Save);
    assert_eq!(app.prompt_text().unwrap(), "/gone/Bracket.sc98: gone");
    assert_eq!(app.prompt_buttons(), ["Save Somewhere Else...", "Cancel"]);
    assert!(app.modified());
    press(&mut app, Key::Enter);
    assert_eq!(save_request(&mut app), "Bracket.sc98");
    app.storage.gone = false;
    app.file_chosen(FileJob::Save, Some("/here/Bracket.sc98"));
    assert!(!app.modified());
}

#[test]
fn a_file_that_is_not_a_part_is_named() {
    let mut app = app();
    app.storage.files.save("notes.sc98", b"SC98").unwrap();
    let before = app.part().clone();
    app.file_chosen(FileJob::Open, Some("notes.sc98"));
    assert!(app.prompt_text().unwrap().contains("notes.sc98"));
    assert_eq!(app.prompt_buttons()[0], "Open Another...");
    assert_eq!(app.part(), &before);
}

#[test]
fn a_recovered_part_counts_as_unsaved() {
    let mut first = app();
    change(&mut first);
    let kept = first.part().to_sc98();
    let mut app = app();
    assert!(app.recover(&kept));
    assert!(app.modified());
    assert!(!app.recover(b"rubbish"));
}

#[test]
fn about_has_every_fact_and_fits() {
    let mut app = app();
    app.run(Command::About);
    let text = app.prompt_text().unwrap().replace('\n', " ");
    for fact in [
        "Version 1.4.0",
        "MIT License",
        "SolidCraft 98 contributors",
        "Nothing leaves your computer.",
        "SolidCraft 98 is a parody. It is not affiliated with, endorsed by, or a replacement for SolidCraft, and it shares no code with it.",
    ] {
        assert!(text.contains(fact), "{fact} not in {text}");
    }
    press(&mut app, Key::Char('l'));
    assert!(app
        .prompt_text()
        .unwrap()
        .contains("Permission is hereby granted"));
    assert!(app.prompt_text().unwrap().lines().count() * 13 < 330);
    press(&mut app, Key::Char('b'));
    press(&mut app, Key::Char('c'));
    let credits = app.prompt_text().unwrap();
    assert!(credits.contains("minifb") && credits.contains("rfd"));
    assert!(credits.lines().count() * 13 < 330);
}

#[test]
fn updates_only_ask_the_host_for_the_page() {
    let mut app = app();
    assert!(app.take_request().is_none());
    app.run(Command::Updates);
    assert_eq!(app.take_request(), Some(Request::Website));
}

#[test]
fn the_pointer_is_exact_to_the_pixel() {
    let mut app = app();
    let click = |app: &mut App<Disk>, x, y, double| {
        app.pointer(Pointer::Press {
            x,
            y,
            button: Button::Left,
            double,
        });
        app.pointer(Pointer::Release);
    };
    // The rectangle tool's first and last pixel, and the gap before it.
    let tool = app.ui.tool_rect(3);
    click(&mut app, tool.x - 1, tool.y, false);
    assert_ne!(app.last_command, Some(Command::Rectangle));
    for (x, y) in [(tool.x, tool.y), (tool.x + tool.w - 1, tool.y + tool.h - 1)] {
        click(&mut app, x, y, false);
        assert_eq!(app.last_command.take(), Some(Command::Rectangle));
        press(&mut app, Key::Escape);
    }
    // One pixel of movement turns the part; a right drag moves it.
    let yaw = app.ui.view.yaw;
    app.pointer(Pointer::Press {
        x: 300,
        y: 200,
        button: Button::Left,
        double: false,
    });
    app.pointer(Pointer::Move { x: 301, y: 200 });
    app.pointer(Pointer::Release);
    assert_ne!(app.ui.view.yaw, yaw);
    let pan = app.ui.view.pan_x;
    app.pointer(Pointer::Press {
        x: 300,
        y: 200,
        button: Button::Right,
        double: false,
    });
    app.pointer(Pointer::Move { x: 303, y: 200 });
    app.pointer(Pointer::Release);
    assert_eq!(app.ui.view.pan_x, pan + 3.);
    // Double-clicking a feature edits it.
    let row = app.ui.layout.timeline_rect();
    click(&mut app, row.x + 40, row.y + 25, false);
    click(&mut app, row.x + 40, row.y + 25, true);
    assert_eq!(app.last_command, Some(Command::Edit));
}

#[test]
fn the_part_windows_own_buttons_work() {
    let mut app = app();
    change(&mut app);
    let press_at = |app: &mut App<Disk>, x| {
        app.pointer(Pointer::Press {
            x,
            y: 85,
            button: Button::Left,
            double: false,
        });
        app.pointer(Pointer::Release);
    };
    press_at(&mut app, 590);
    assert_eq!(app.last_command, Some(Command::Cascade));
    press_at(&mut app, 622);
    assert_eq!(app.prompt_buttons()[1], "Don't Save");
}

#[test]
fn typing_replaces_a_number_and_a_comma_is_a_decimal_point() {
    let mut app = app();
    app.run(Command::New);
    press(&mut app, Key::Char('r'));
    for c in "12,5".chars() {
        press(&mut app, Key::Char(c));
    }
    press(&mut app, Key::Tab);
    for c in "80/2".chars() {
        press(&mut app, Key::Char(c));
    }
    press(&mut app, Key::Enter);
    let f = app.part().feature(1).unwrap();
    assert_eq!((f.p1, f.p2), (12.5, 40.));
}

#[test]
fn deleting_what_others_stand_on_asks() {
    let mut app = app();
    app.ui.selected = Some(0);
    press(&mut app, Key::Backspace);
    assert_eq!(app.prompt_buttons(), ["Delete", "Cancel"]);
    press(&mut app, Key::Escape);
    assert!(!app.part().features().is_empty());
    press(&mut app, Key::Backspace);
    press(&mut app, Key::Char('d'));
    assert!(app.part().features().is_empty());
}
