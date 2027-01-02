//! macOS. The window library reports sizes in points and only after a drag of
//! the window's edge, closes the window before anyone is asked, and ends the
//! program from its Quit item. This asks the system itself instead.
use super::{MENU_ABOUT, MENU_QUIT, MENU_UPDATES};
use crate::{
    canvas::{picture, whole_scale},
    files::Place,
    keys::Held,
};
use minifb::{Key, Menu, MouseButton, Scale, ScaleMode, Window, WindowOptions, MENU_KEY_CTRL};
use objc2::{rc::Retained, MainThreadMarker};
use objc2_app_kit::{
    NSApplication, NSEvent, NSEventModifierFlags, NSEventType, NSScreen, NSWindow,
    NSWindowStyleMask,
};
use objc2_foundation::{NSPoint, NSRect, NSSize};
use sc98_app::Layout;
use std::process::Command;

/// Room for a title bar when the first size is chosen.
const TITLE_BAR: f64 = 32.;

pub struct System {
    mtm: MainThreadMarker,
    app: Retained<NSApplication>,
    window: Retained<NSWindow>,
    last_release: f64,
    released: bool,
}
impl System {
    pub fn open(
        title: &str,
        layout: Layout,
        place: Option<Place>,
    ) -> minifb::Result<(Window, Self)> {
        let failed = |why: &str| minifb::Error::WindowCreate(why.into());
        let mtm = MainThreadMarker::new().ok_or_else(|| failed("Not on the main thread"))?;
        let place = place.filter(|p| on_a_screen(mtm, p));
        let (width, height) = match place {
            Some(p) => (p.width, p.height),
            None => first_size(mtm, layout),
        };
        let window = Window::new(
            title,
            width,
            height,
            WindowOptions {
                resize: true,
                scale: Scale::X1,
                scale_mode: ScaleMode::Stretch,
                ..WindowOptions::default()
            },
        )?;
        let app = NSApplication::sharedApplication(mtm);
        let ours = app
            .windows()
            .iter()
            .find(|w| w.title().to_string() == title)
            .ok_or_else(|| failed("The window did not open"))?;
        let (w, h) = picture(layout);
        ours.setContentMinSize(NSSize::new(w as f64, h as f64));
        if let Some(p) = place {
            ours.setFrameOrigin(NSPoint::new(p.x as f64, p.y as f64));
        }
        let system = Self {
            mtm,
            app,
            window: ours,
            last_release: 0.,
            released: false,
        };
        Ok((window, system))
    }
    /// The part of the window below its title bar, in points.
    fn content(&self) -> NSSize {
        let frame = self.window.frame();
        if self
            .window
            .styleMask()
            .contains(NSWindowStyleMask::FullScreen)
        {
            return frame.size;
        }
        NSWindow::contentRectForFrameRect_styleMask(frame, NSWindowStyleMask::Titled, self.mtm).size
    }
    /// Once every window event was handled.
    pub fn updated(&mut self) {
        // A tap on a touchpad can press and release between two looks.
        let release = self
            .app
            .currentEvent()
            .filter(|e| {
                e.r#type() == NSEventType::LeftMouseUp
                    && e.windowNumber() == self.window.windowNumber()
            })
            .map(|e| e.timestamp());
        if let Some(at) = release.filter(|at| *at != self.last_release) {
            self.last_release = at;
            self.released = true;
        }
    }
    /// True once for each release of the left button that was seen.
    pub fn released(&mut self) -> bool {
        std::mem::take(&mut self.released)
    }
    /// Left and right button, as they are now. The library can miss a release
    /// that went to a file dialog.
    pub fn buttons(&self, window: &Window) -> (bool, bool) {
        let down = NSEvent::pressedMouseButtons();
        (
            down & 1 != 0 && window.get_mouse_down(MouseButton::Left),
            down & 2 != 0 && window.get_mouse_down(MouseButton::Right),
        )
    }
    pub fn size(&self, _window: &Window) -> (usize, usize) {
        let content = self.content();
        let scale = self.window.backingScaleFactor();
        (
            (content.width * scale).round() as usize,
            (content.height * scale).round() as usize,
        )
    }
    pub fn pointer(&self, _window: &Window) -> Option<(f32, f32)> {
        let at = self.window.mouseLocationOutsideOfEventStream();
        let scale = self.window.backingScaleFactor();
        Some((
            (at.x * scale) as f32,
            ((self.content().height - at.y) * scale) as f32,
        ))
    }
    pub fn place(&self, _window: &Window) -> Option<Place> {
        if self
            .window
            .styleMask()
            .contains(NSWindowStyleMask::FullScreen)
        {
            return None;
        }
        let at = self.window.frame().origin;
        let size = self.content();
        Some(Place {
            x: at.x as isize,
            y: at.y as isize,
            width: size.width as usize,
            height: size.height as usize,
        })
    }
    pub fn close_pressed(&self, window: &Window) -> bool {
        // The library remembers the first press for ever, so look at the window.
        !window.is_open()
            && !self.window.isVisible()
            && !self.window.isMiniaturized()
            && !self.app.isHidden()
    }
    pub fn show_again(&self) -> bool {
        self.window.makeKeyAndOrderFront(None);
        true
    }
    pub fn active(&self, _window: &mut Window) -> bool {
        self.app.isActive()
    }
    pub fn held(&self) -> Option<Held> {
        let flags = NSEvent::modifierFlags_class();
        Some(Held {
            command: flags.contains(NSEventModifierFlags::Command),
            control: flags.contains(NSEventModifierFlags::Control),
            shift: flags.contains(NSEventModifierFlags::Shift),
            // The system does not say which of the two Option keys.
            alt: flags.contains(NSEventModifierFlags::Option),
            alt_gr: flags.contains(NSEventModifierFlags::Option),
        })
    }
    pub fn set_edited(&self, edited: bool) {
        if self.window.isDocumentEdited() != edited {
            self.window.setDocumentEdited(edited);
        }
    }
    pub fn minimise(&self) {
        self.window.miniaturize(None);
    }
    /// Put our About, Check for Updates, and Quit into the application menu.
    /// The library's own Quit would end the program without a question.
    pub fn add_menu(&self, window: &mut Window) {
        let Ok(mut menu) = Menu::new("SolidCraft 98") else {
            return;
        };
        menu.add_item("About SolidCraft 98", MENU_ABOUT).build();
        menu.add_item("Check for Updates...", MENU_UPDATES).build();
        menu.add_item("Quit SolidCraft 98", MENU_QUIT)
            .shortcut(Key::Q, MENU_KEY_CTRL)
            .build();
        window.add_menu(&menu);
        let Some(bar) = self.app.mainMenu() else {
            return;
        };
        let items = bar.itemArray();
        let (Some(first), Some(last)) = (items.iter().next(), items.iter().last()) else {
            return;
        };
        let (Some(app_menu), Some(ours)) = (first.submenu(), last.submenu()) else {
            return;
        };
        for old in app_menu.itemArray().iter() {
            let title = old.title().to_string();
            if title.starts_with("About ") || title.starts_with("Quit ") {
                app_menu.removeItem(&old);
            }
        }
        for (at, item) in ours.itemArray().iter().enumerate() {
            ours.removeItem(&item);
            if item.title().to_string().starts_with("Quit ") {
                app_menu.addItem(&item);
            } else {
                app_menu.insertItem_atIndex(&item, at as isize);
            }
        }
        self.app.setWindowsMenu(None);
        bar.removeItem(&last);
    }
    pub fn browse(address: &str) -> std::io::Result<()> {
        Command::new("/usr/bin/open")
            .arg(address)
            .spawn()
            .map(|_| ())
    }
}

/// As large as fits the screen at a whole number of its own pixels.
fn first_size(mtm: MainThreadMarker, layout: Layout) -> (usize, usize) {
    let (w, h) = picture(layout);
    let Some(screen) = NSScreen::mainScreen(mtm) else {
        return (w, h);
    };
    let room = screen.visibleFrame().size;
    let density = screen.backingScaleFactor().max(1.);
    let pixels = (
        (room.width * density) as usize,
        ((room.height - TITLE_BAR).max(0.) * density) as usize,
    );
    // Never below one point for each pixel: half-size text is not readable.
    let scale = (whole_scale(pixels, layout) as f64 / density).max(1.);
    ((w as f64 * scale) as usize, (h as f64 * scale) as usize)
}
/// A remembered place counts only while its title bar can be reached.
fn on_a_screen(mtm: MainThreadMarker, p: &Place) -> bool {
    let middle = p.x as f64 + p.width as f64 / 2.;
    let top = p.y as f64 + p.height as f64 + TITLE_BAR / 2.;
    NSScreen::screens(mtm).iter().any(|screen| {
        let NSRect { origin, size } = screen.visibleFrame();
        (origin.x..origin.x + size.width).contains(&middle)
            && (origin.y..origin.y + size.height + TITLE_BAR).contains(&top)
    })
}
