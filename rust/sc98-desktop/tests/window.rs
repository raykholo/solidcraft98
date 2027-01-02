//! Keys, scaling, files, and folders of the desktop window.
use minifb::{InputCallback, Key as Host};
use sc98_app::{App, Command, FileJob, Layout};
use sc98_desktop::{
    canvas::{whole_scale, Canvas},
    files::{with_ending, Disk, Folders, Place},
    keys::{Held, Input, Keyboard, Queue, Typed},
    steps::{self, Step},
    ABOUT,
};
use sc98_term::{Event, Key, KeyEvent, Modifiers};
use std::{fs, path::PathBuf};

struct Temp(PathBuf);
impl Temp {
    fn new(name: &str) -> Self {
        let path = std::env::temp_dir().join(format!("sc98-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&path);
        fs::create_dir_all(&path).unwrap();
        Self(path)
    }
    fn file(&self, name: &str) -> String {
        self.0.join(name).to_string_lossy().into_owned()
    }
}
impl Drop for Temp {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}
fn key(key: Key) -> Option<Typed> {
    Some(Typed::Event(Event::Key(KeyEvent {
        key,
        modifiers: Modifiers::default(),
    })))
}
fn feed(keyboard: &mut Keyboard, inputs: &[Input]) -> Vec<Typed> {
    inputs.iter().filter_map(|i| keyboard.feed(*i)).collect()
}

#[test]
fn text_is_what_the_keyboard_layout_types() {
    let mut k = Keyboard::default();
    // German: the key where others have Y types z, and Shift+7 types a slash.
    let typed = feed(
        &mut k,
        &[
            Input::Key(Host::Y, true),
            Input::Char('z'),
            Input::Key(Host::Y, false),
            Input::Key(Host::LeftShift, true),
            Input::Key(Host::Key7, true),
            Input::Char('/'),
        ],
    );
    assert_eq!(
        typed,
        [key(Key::Char('z')).unwrap(), key(Key::Char('/')).unwrap()]
    );
}

#[test]
fn keys_that_type_nothing_come_through_once() {
    let mut k = Keyboard::default();
    for (host, want) in [
        (Host::Enter, Key::Enter),
        (Host::NumPadEnter, Key::Enter),
        (Host::Escape, Key::Escape),
        (Host::Tab, Key::Tab),
        (Host::Backspace, Key::Backspace),
        (Host::Delete, Key::Delete),
        (Host::Up, Key::Up),
        (Host::Left, Key::Left),
        (Host::F1, Key::Function(1)),
        (Host::F5, Key::Function(5)),
    ] {
        assert_eq!(k.feed(Input::Key(host, true)), key(want));
        // The Mac also reports a private character for arrows and function keys.
        assert_eq!(k.feed(Input::Char('\u{f700}')), None);
        assert_eq!(k.feed(Input::Char('\r')), None);
        assert_eq!(k.feed(Input::Key(host, false)), None);
    }
    assert_eq!(k.feed(Input::Key(Host::A, true)), None);
    assert_eq!(k.feed(Input::Char('a')), key(Key::Char('a')));
}

#[test]
fn shortcuts_follow_the_layout_on_the_mac() {
    let mut k = Keyboard::default();
    k.feed(Input::Key(Host::LeftSuper, true));
    for (c, command) in [
        ('n', Command::New),
        ('o', Command::Open),
        ('s', Command::Save),
        ('z', Command::Undo),
        ('q', Command::Exit),
        ('w', Command::Exit),
    ] {
        assert_eq!(k.feed(Input::Key(Host::Y, true)), None);
        assert_eq!(k.feed(Input::Char(c)), Some(Typed::Run(command)));
    }
    k.feed(Input::Key(Host::LeftShift, true));
    assert_eq!(k.feed(Input::Char('S')), Some(Typed::Run(Command::SaveAs)));
    // Cmd with another letter is not that letter.
    assert_eq!(k.feed(Input::Char('r')), None);
}

#[test]
fn control_alt_and_held_keys() {
    let mut k = Keyboard::default();
    k.feed(Input::Key(Host::LeftCtrl, true));
    assert_eq!(
        k.feed(Input::Key(Host::S, true)),
        Some(Typed::Run(Command::Save))
    );
    assert_eq!(k.feed(Input::Char('s')), None);
    // AltGr arrives as Ctrl and the right Alt, and types.
    k.feed(Input::Key(Host::RightAlt, true));
    assert_eq!(k.feed(Input::Key(Host::Q, true)), None);
    assert_eq!(k.feed(Input::Char('@')), key(Key::Char('@')));
    k.release_all();
    k.feed(Input::Key(Host::LeftAlt, true));
    assert_eq!(
        k.feed(Input::Key(Host::F, true)),
        Some(Typed::Event(Event::Key(KeyEvent {
            key: Key::Char('f'),
            modifiers: Modifiers::ALT,
        })))
    );
    assert_eq!(k.feed(Input::Char('ƒ')), None);
    // Cmd was let go in another program.
    k.feed(Input::Key(Host::LeftSuper, true));
    k.agree(Held::default());
    assert_eq!(k.held, Held::default());
}

#[test]
fn the_queue_keeps_short_presses_in_order() {
    let mut queue = Queue::default();
    queue.set_key_state(Host::R, true);
    queue.add_char('r' as u32);
    queue.set_key_state(Host::R, false);
    queue.add_char(0xd800);
    assert_eq!(
        queue.take(),
        [
            Input::Key(Host::R, true),
            Input::Char('r'),
            Input::Key(Host::R, false)
        ]
    );
    assert!(queue.take().is_empty());
}

#[test]
fn whole_number_scaling_fits_common_screens() {
    // 1440 x 900 points on a Retina screen, and a plain 1920 x 1080 screen,
    // without the menu bar, the Dock, and a title bar.
    assert_eq!(whole_scale((2880, 1546), Layout::Classic), 3);
    assert_eq!(whole_scale((1920, 953), Layout::Classic), 2);
    assert_eq!(whole_scale((300, 200), Layout::Classic), 1);
}

#[test]
fn pixels_stay_square_and_the_pointer_finds_them() {
    let mut canvas = Canvas::new(Layout::Classic);
    let mut screen = vec![0u16; 640 * 480];
    screen[22 * 640] = 0xffff; // first pixel below the drawn title bar
    screen[479 * 640 + 639] = 0xffff;
    for size in [
        (1280, 916),
        (1500, 1000),
        (1919, 1401),
        (640, 458),
        (400, 300),
    ] {
        canvas.resize(size);
        canvas.draw(&screen);
        assert_eq!(canvas.pixels.len(), size.0 * size.1);
        let scale = canvas.scale();
        let white: Vec<usize> = (0..canvas.pixels.len())
            .filter(|&i| canvas.pixels[i] == 0xffffff)
            .collect();
        if size.0 < 640 {
            continue;
        }
        assert_eq!(white.len(), 2 * scale * scale, "{size:?}");
        for (at, want) in [(white[0], (0, 22)), (white[white.len() - 1], (639, 479))] {
            let (x, y) = (at % size.0, at / size.0);
            assert_eq!(canvas.point(x as f32 + 0.5, y as f32 + 0.5), want);
        }
    }
    canvas.resize((1500, 1000));
    assert_eq!(canvas.pixels[0], 0x008080);
    assert!(canvas.point(0., 500.).0 < 0);
}

#[test]
fn first_use_makes_the_folder_with_the_samples() {
    let temp = Temp::new("first");
    let folders = Folders::new(&temp.0.join("Documents"), temp.0.join("settings"));
    let parts = folders.parts().unwrap().to_path_buf();
    assert!(parts.ends_with("Documents/SolidCraft 98"));
    assert_eq!(fs::read_dir(&parts).unwrap().count(), 4);
    for entry in fs::read_dir(&parts).unwrap() {
        let path = entry.unwrap().path();
        let mut app: App<Disk> = App::sample(Layout::Classic, Disk).unwrap();
        app.windowed(ABOUT);
        app.open_named(&path.to_string_lossy()).unwrap();
        assert!(!app.part().features().is_empty(), "{path:?}");
        assert!(!app.modified());
    }
    // A sample that was thrown away stays away.
    fs::remove_file(parts.join("Flange.solidcraft")).unwrap();
    folders.parts().unwrap();
    assert!(!parts.join("Flange.solidcraft").exists());
}

#[test]
fn a_folder_that_cannot_be_made_is_named() {
    let temp = Temp::new("blocked");
    fs::write(temp.0.join("Documents"), b"a file").unwrap();
    let folders = Folders::new(&temp.0.join("Documents"), temp.0.join("settings"));
    let text = folders.parts().unwrap_err();
    assert!(text.contains("SolidCraft 98") && text.contains("Documents"));
}

#[test]
fn saving_into_a_folder_that_is_gone_names_it() {
    let temp = Temp::new("gone");
    let folder = temp.0.join("Shop Drawings");
    fs::create_dir(&folder).unwrap();
    let file = folder.join("Bracket.sc98").to_string_lossy().into_owned();
    let mut app: App<Disk> = App::sample(Layout::Classic, Disk).unwrap();
    app.windowed(ABOUT);
    app.file_chosen(FileJob::Save, Some(&file));
    assert!(app.prompt_text().is_none());
    fs::remove_dir_all(&folder).unwrap();
    app.run(Command::Save);
    let text = app.prompt_text().unwrap().replace('\n', " ");
    assert!(text.contains("\"Bracket.sc98\" was not saved."), "{text}");
    assert!(
        text.contains("The folder \"Shop Drawings\" is not there any more."),
        "{text}"
    );
    assert_eq!(app.prompt_buttons()[0], "Save Somewhere Else...");
}

#[test]
fn a_missing_file_and_a_wrong_file_are_named() {
    let temp = Temp::new("missing");
    let mut app: App<Disk> = App::sample(Layout::Classic, Disk).unwrap();
    app.windowed(ABOUT);
    app.file_chosen(FileJob::Open, Some(&temp.file("Nothing.sc98")));
    assert!(app.prompt_text().unwrap().contains("\"Nothing.sc98\""));
    assert_eq!(app.prompt_buttons()[0], "Open Another...");
    fs::write(temp.0.join("Letter.solidcraft"), b"Dear Sir").unwrap();
    app.file_chosen(FileJob::Open, Some(&temp.file("Letter.solidcraft")));
    assert!(app.prompt_text().unwrap().contains("\"Letter.solidcraft\""));
}

#[test]
fn window_place_and_unsaved_part_are_remembered() {
    let temp = Temp::new("settings");
    let folders = Folders::new(&temp.0, temp.0.join("a/b"));
    assert_eq!(folders.load_place(), None);
    let place = Place {
        x: -40,
        y: 90,
        width: 1280,
        height: 916,
    };
    folders.save_place(place).unwrap();
    assert_eq!(folders.load_place(), Some(place));
    fs::write(temp.0.join("a/b/window.txt"), "1 2 three 4").unwrap();
    assert_eq!(folders.load_place(), None);
    folders.keep_unsaved(b"SC98").unwrap();
    assert_eq!(folders.load_unsaved().unwrap(), b"SC98");
    folders.forget_unsaved();
    assert!(folders.load_unsaved().is_none());
}

#[test]
fn endings_are_added_once() {
    for (name, job, want) in [
        ("a", FileJob::Save, "a.sc98"),
        ("a.SC98", FileJob::Save, "a.SC98"),
        ("a 2.5", FileJob::Save, "a 2.5.sc98"),
        ("a", FileJob::Export, "a.stl"),
        ("a", FileJob::Open, "a"),
    ] {
        assert_eq!(with_ending(name.into(), job), PathBuf::from(want));
    }
}

#[test]
fn steps_are_read_or_refused() {
    let steps = steps::parse("run new; key enter; type 12; file /tmp/a b.sc98; wait 20").unwrap();
    assert_eq!(steps.len(), 6);
    assert_eq!(steps[4], Step::File("/tmp/a b.sc98".into()));
    assert!(steps::parse("dance").is_err());
    assert!(steps::parse("run nothing").is_err());
}

#[test]
fn about_repeats_the_readme() {
    let readme = include_str!("../../../README.md")
        .replace("> ", "")
        .replace("**", "")
        .replace('\n', " ");
    let mut app: App<Disk> = App::sample(Layout::Classic, Disk).unwrap();
    app.windowed(ABOUT);
    app.run(Command::About);
    let text = app.prompt_text().unwrap().replace('\n', " ");
    let parody = &text[text.find("SolidCraft 98 is a parody").unwrap()..];
    assert!(readme.contains(parody), "{parody}");
}
