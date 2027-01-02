//! The few things each system does in its own way.
#[cfg(target_os = "macos")]
mod mac;
#[cfg(target_os = "macos")]
pub use mac::System;
#[cfg(not(target_os = "macos"))]
mod other;
#[cfg(not(target_os = "macos"))]
pub use other::System;

/// Items the program adds to the Mac's own application menu.
pub const MENU_ABOUT: usize = 1;
pub const MENU_UPDATES: usize = 2;
pub const MENU_QUIT: usize = 3;
