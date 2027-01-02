//! `--play`: run the program by itself, for pictures and checks.
//!
//! Steps are separated by `;`. They take the same way as the person's own keys.
use crate::keys::Typed;
use sc98_app::Command;
use sc98_term::{Event, Key, KeyEvent, Modifiers};
use std::{collections::VecDeque, path::PathBuf, time::Duration};

#[derive(Clone, Debug, PartialEq)]
pub enum Step {
    Wait(Duration),
    /// Go on when this file exists.
    Until(PathBuf),
    Do(Typed),
    /// The answer to the next file dialog.
    File(PathBuf),
    /// Save the program's own screen as a PNG.
    Shot(PathBuf),
}

pub fn parse(text: &str) -> Result<VecDeque<Step>, String> {
    let mut steps = VecDeque::new();
    for step in text.split(';').map(str::trim).filter(|s| !s.is_empty()) {
        let (verb, rest) = step.split_once(' ').unwrap_or((step, ""));
        let rest = rest.trim();
        let bad = || format!("--play does not know: {step}");
        let key = |key| {
            Step::Do(Typed::Event(Event::Key(KeyEvent {
                key,
                modifiers: Modifiers::default(),
            })))
        };
        match verb {
            "wait" => steps.push_back(Step::Wait(Duration::from_millis(
                rest.parse().map_err(|_| bad())?,
            ))),
            "until" if !rest.is_empty() => steps.push_back(Step::Until(rest.into())),
            "file" if !rest.is_empty() => steps.push_back(Step::File(rest.into())),
            "shot" if !rest.is_empty() => steps.push_back(Step::Shot(rest.into())),
            "type" => steps.extend(rest.chars().map(|c| key(Key::Char(c)))),
            "key" => steps.push_back(key(match rest {
                "enter" => Key::Enter,
                "escape" => Key::Escape,
                "tab" => Key::Tab,
                "up" => Key::Up,
                "down" => Key::Down,
                "left" => Key::Left,
                "right" => Key::Right,
                _ => return Err(bad()),
            })),
            "run" => steps.push_back(Step::Do(Typed::Run(match rest {
                "new" => Command::New,
                "open" => Command::Open,
                "save" => Command::Save,
                "save-as" => Command::SaveAs,
                "export" => Command::Export,
                "about" => Command::About,
                "exit" => Command::Exit,
                _ => return Err(bad()),
            }))),
            _ => return Err(bad()),
        }
    }
    Ok(steps)
}
