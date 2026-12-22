//! `power.gamepadWakesDisplay`: which gamepad input lights a screen that
//! idling or the power button turned off. Gamepad input keeps a lit screen
//! lit whichever it is.
//!
//! `home`, the default and the value for anything this does not know, is
//! Denial's own rule: only a press of the home (guide) button. `never`
//! leaves a dark screen dark; `any` lets every button and stick light it.

use serde_json::{Map, Value};

use super::SettingsManager;

/// Which gamepad input lights a dark screen.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub(crate) enum GamepadWake {
    /// The home (guide) button alone, `BTN_MODE`.
    #[default]
    Home,
    Never,
    Any,
}

impl GamepadWake {
    /// The setting's value: `home`, `never` or `any`.
    fn from_setting(value: &str) -> Option<Self> {
        match value {
            "home" => Some(Self::Home),
            "never" => Some(Self::Never),
            "any" => Some(Self::Any),
            _ => None,
        }
    }

    /// Whether gamepad input lights a dark screen: [home] is a press of the
    /// home button among it, [any] any button or stick step.
    pub(crate) fn lights(self, home: bool, any: bool) -> bool {
        match self {
            Self::Home => home,
            Self::Never => false,
            Self::Any => any,
        }
    }
}

impl SettingsManager {
    /// `power.gamepadWakesDisplay`.
    pub(crate) fn gamepad_wakes_display(&self) -> GamepadWake {
        gamepad_wakes_display(&self.document)
    }
}

fn gamepad_wakes_display(document: &Map<String, Value>) -> GamepadWake {
    document
        .get("power")
        .and_then(Value::as_object)
        .and_then(|power| power.get("gamepadWakesDisplay"))
        .and_then(Value::as_str)
        .and_then(GamepadWake::from_setting)
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::super::default_document;
    use super::*;

    fn document(value: Value) -> Map<String, Value> {
        value.as_object().cloned().unwrap()
    }

    #[test]
    fn the_home_button_alone_lights_a_dark_screen_by_default() {
        for mobile in [true, false] {
            let (document, _, _) = default_document(mobile);
            assert_eq!(gamepad_wakes_display(&document), GamepadWake::Home);
        }
        assert_eq!(
            gamepad_wakes_display(&document(serde_json::json!({}))),
            GamepadWake::Home
        );
    }

    #[test]
    fn the_document_chooses_never_or_any_and_unknown_values_mean_home() {
        let read = |value: Value| {
            gamepad_wakes_display(&document(
                serde_json::json!({"power": {"gamepadWakesDisplay": value}}),
            ))
        };
        assert_eq!(read(Value::from("never")), GamepadWake::Never);
        assert_eq!(read(Value::from("any")), GamepadWake::Any);
        assert_eq!(read(Value::from("home")), GamepadWake::Home);
        assert_eq!(read(Value::from("sometimes")), GamepadWake::Home);
        assert_eq!(read(Value::from(true)), GamepadWake::Home);
    }

    #[test]
    fn each_choice_lights_a_dark_screen_for_its_own_input() {
        // (home pressed, any input)
        let inputs = [(true, true), (false, true), (false, false)];
        let lit = |wake: GamepadWake| inputs.map(|(home, any)| wake.lights(home, any));
        assert_eq!(lit(GamepadWake::Home), [true, false, false]);
        assert_eq!(lit(GamepadWake::Never), [false, false, false]);
        assert_eq!(lit(GamepadWake::Any), [true, true, false]);
    }
}
