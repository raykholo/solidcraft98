//! Keys and typed text from the window, as the program's events.
//!
//! Text comes from the system's text input, so every keyboard layout types its
//! own letters. Key codes are used only for keys that type nothing.
use minifb::{InputCallback, Key as HostKey};
use sc98_app::Command;
use sc98_term::{Event, Key, KeyEvent, Modifiers};
use std::{cell::RefCell, rc::Rc};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Input {
    Key(HostKey, bool),
    Char(char),
}

/// Collects input in the order it happened. Short presses are never lost, as
/// they would be when asking once per frame which keys are down.
#[derive(Clone, Default)]
pub struct Queue(Rc<RefCell<Vec<Input>>>);
impl Queue {
    pub fn take(&self) -> Vec<Input> {
        std::mem::take(&mut self.0.borrow_mut())
    }
}
impl InputCallback for Queue {
    fn add_char(&mut self, code: u32) {
        if let Some(c) = char::from_u32(code) {
            self.0.borrow_mut().push(Input::Char(c));
        }
    }
    fn set_key_state(&mut self, key: HostKey, down: bool) {
        self.0.borrow_mut().push(Input::Key(key, down));
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Typed {
    Event(Event),
    Run(Command),
    Minimise,
}

/// Which modifier keys are down.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Held {
    pub command: bool,
    pub control: bool,
    pub shift: bool,
    pub alt: bool,
    /// The right Alt key types characters (AltGr, or Option on a Mac).
    pub alt_gr: bool,
}

#[derive(Default)]
pub struct Keyboard {
    pub held: Held,
    swallow: bool,
}
impl Keyboard {
    /// Forget held keys, for when their release went to another window.
    pub fn release_all(&mut self) {
        *self = Self::default();
    }
    /// Let go of every key that is up in truth. Never presses one.
    pub fn agree(&mut self, real: Held) {
        let held = &mut self.held;
        held.command &= real.command;
        held.control &= real.control;
        held.shift &= real.shift;
        held.alt &= real.alt;
        held.alt_gr &= real.alt_gr;
    }
    pub fn feed(&mut self, input: Input) -> Option<Typed> {
        match input {
            Input::Key(key, down) => self.key(key, down),
            Input::Char(c) => self.text(c),
        }
    }
    fn key(&mut self, key: HostKey, down: bool) -> Option<Typed> {
        let held = &mut self.held;
        match key {
            HostKey::LeftSuper | HostKey::RightSuper => held.command = down,
            HostKey::LeftCtrl | HostKey::RightCtrl => held.control = down,
            HostKey::LeftShift | HostKey::RightShift => held.shift = down,
            HostKey::LeftAlt => held.alt = down,
            HostKey::RightAlt => held.alt_gr = down,
            _ if down => return self.press(key),
            _ => {}
        }
        None
    }
    fn press(&mut self, key: HostKey) -> Option<Typed> {
        self.swallow = false;
        if self.held.control && !self.held.alt_gr {
            if let Some(c) = letter(key) {
                self.swallow = true;
                return self.shortcut(c);
            }
        }
        if self.held.alt && !self.held.command && !self.held.control {
            if let Some(c) = letter(key).filter(|c| "festvwh".contains(*c)) {
                // Alt and a letter opens a menu; the sign it would type is not text.
                self.swallow = true;
                return Some(typed(Key::Char(c), Modifiers::ALT));
            }
        }
        let key = match key {
            HostKey::Enter | HostKey::NumPadEnter => Key::Enter,
            HostKey::Escape => Key::Escape,
            HostKey::Tab => Key::Tab,
            HostKey::Backspace => Key::Backspace,
            HostKey::Delete => Key::Delete,
            HostKey::Up => Key::Up,
            HostKey::Down => Key::Down,
            HostKey::Left => Key::Left,
            HostKey::Right => Key::Right,
            HostKey::Home => Key::Home,
            HostKey::End => Key::End,
            HostKey::F1 => Key::Function(1),
            HostKey::F5 => Key::Function(5),
            _ => return None,
        };
        self.swallow = true;
        Some(typed(key, Modifiers::default()))
    }
    fn text(&mut self, c: char) -> Option<Typed> {
        // The Mac reports arrows and function keys as private characters.
        if self.swallow || c.is_control() || ('\u{e000}'..='\u{f8ff}').contains(&c) {
            return None;
        }
        if self.held.command {
            return self.shortcut(c.to_ascii_lowercase());
        }
        Some(typed(Key::Char(c), Modifiers::default()))
    }
    fn shortcut(&self, c: char) -> Option<Typed> {
        Some(Typed::Run(match c {
            'n' => Command::New,
            'o' => Command::Open,
            's' if self.held.shift => Command::SaveAs,
            's' => Command::Save,
            'z' => Command::Undo,
            'q' | 'w' => Command::Exit,
            'm' if self.held.command => return Some(Typed::Minimise),
            _ => return None,
        }))
    }
}
fn typed(key: Key, modifiers: Modifiers) -> Typed {
    Typed::Event(Event::Key(KeyEvent { key, modifiers }))
}
fn letter(key: HostKey) -> Option<char> {
    use HostKey::*;
    const LETTERS: [HostKey; 26] = [
        A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, V, W, X, Y, Z,
    ];
    let at = LETTERS.iter().position(|k| *k == key)?;
    Some(char::from(b'a' + at as u8))
}
