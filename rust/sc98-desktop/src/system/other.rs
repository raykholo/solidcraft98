//! Windows and Linux: the window library's own answers are right here.
use crate::{canvas::picture, files::Place, keys::Held};
use minifb::{MouseButton, MouseMode, Scale, ScaleMode, Window, WindowOptions};
use sc98_app::Layout;
use std::process::Command;

pub struct System;
impl System {
    pub fn open(
        title: &str,
        layout: Layout,
        place: Option<Place>,
    ) -> minifb::Result<(Window, Self)> {
        let (w, h) = picture(layout);
        let (width, height, scale) = match place {
            Some(p) => (p.width, p.height, Scale::X1),
            None => (w, h, Scale::FitScreen),
        };
        let mut window = Window::new(
            title,
            width,
            height,
            WindowOptions {
                resize: true,
                scale,
                scale_mode: ScaleMode::Stretch,
                ..WindowOptions::default()
            },
        )?;
        if let Some(p) = place {
            window.set_position(p.x, p.y);
        }
        Ok((window, Self))
    }
    /// Once every window event was handled.
    pub fn updated(&mut self) {}
    pub fn size(&self, window: &Window) -> (usize, usize) {
        window.get_size()
    }
    pub fn pointer(&self, window: &Window) -> Option<(f32, f32)> {
        window.get_unscaled_mouse_pos(MouseMode::Pass)
    }
    pub fn place(&self, window: &Window) -> Option<Place> {
        let (x, y) = window.get_position();
        let (width, height) = window.get_size();
        Some(Place {
            x,
            y,
            width,
            height,
        })
    }
    pub fn close_pressed(&self, window: &Window) -> bool {
        !window.is_open()
    }
    /// Bring a window back whose close button was pressed. False when a new
    /// window has to take its place.
    pub fn show_again(&self) -> bool {
        false
    }
    pub fn active(&self, window: &mut Window) -> bool {
        window.is_active()
    }
    /// The modifier keys that are down now, if the system can be asked.
    pub fn held(&self) -> Option<Held> {
        None
    }
    /// True when a release of the left button was seen that a look at the
    /// button alone can miss.
    pub fn released(&mut self) -> bool {
        false
    }
    /// Left and right button, as they are now.
    pub fn buttons(&self, window: &Window) -> (bool, bool) {
        (
            window.get_mouse_down(MouseButton::Left),
            window.get_mouse_down(MouseButton::Right),
        )
    }
    pub fn set_edited(&self, _edited: bool) {}
    pub fn minimise(&self) {}
    pub fn add_menu(&self, _window: &mut Window) {}
    pub fn browse(address: &str) -> std::io::Result<()> {
        let mut command = if cfg!(windows) {
            let mut c = Command::new("rundll32");
            c.arg("url.dll,FileProtocolHandler");
            c
        } else {
            Command::new("xdg-open")
        };
        command.arg(address).spawn().map(|_| ())
    }
}
