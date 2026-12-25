//! Whether the PIN that unlocked the session is still on its way to the
//! denial-pin PAM service. The session opens first and the hand-off runs
//! after it, so a step that follows the unlock (deniald's keyring step) waits
//! here before it looks at the keyring: the hand-off may be opening it.
//!
//! An unlock that will hand its PIN on marks it pending before the session
//! opens; the hand-off clears it when PAM answered, whatever the answer.
//! Only a flag crosses here, never the PIN.

use std::sync::{Condvar, Mutex};
use std::time::{Duration, Instant};

/// A pending flag and the wake-up for those waiting on it.
pub(crate) struct HandOff {
    pending: Mutex<bool>,
    settled: Condvar,
}

/// The session's hand-off.
pub(crate) static HAND_OFF: HandOff = HandOff::new();

impl HandOff {
    const fn new() -> Self {
        Self {
            pending: Mutex::new(false),
            settled: Condvar::new(),
        }
    }

    /// An unlock will hand its PIN on: called before the session opens.
    pub(crate) fn begin(&self) {
        *self.pending.lock().unwrap_or_else(|e| e.into_inner()) = true;
    }

    /// The hand-off is over, done or failed.
    pub(crate) fn end(&self) {
        *self.pending.lock().unwrap_or_else(|e| e.into_inner()) = false;
        self.settled.notify_all();
    }

    /// Waits until no hand-off is pending, at most `limit`. Whether none is.
    fn wait(&self, limit: Duration) -> bool {
        let until = Instant::now() + limit;
        let mut pending = self.pending.lock().unwrap_or_else(|e| e.into_inner());
        while *pending {
            let left = until.saturating_duration_since(Instant::now());
            if left.is_zero() {
                return false;
            }
            pending = self
                .settled
                .wait_timeout(pending, left)
                .unwrap_or_else(|e| e.into_inner())
                .0;
        }
        true
    }
}

/// Waits until the PIN that unlocked the session was handed on, at most
/// `limit`. Whether no hand-off is pending.
pub fn wait_for_pin_hand_off(limit: Duration) -> bool {
    HAND_OFF.wait(limit)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_step_waits_for_the_hand_off_and_no_longer() {
        static ONE: HandOff = HandOff::new();
        assert!(ONE.wait(Duration::ZERO), "none pending");
        ONE.begin();
        assert!(!ONE.wait(Duration::from_millis(20)), "bounded");
        let hand_off = std::thread::spawn(|| {
            std::thread::sleep(Duration::from_millis(30));
            ONE.end();
        });
        let started = Instant::now();
        assert!(ONE.wait(Duration::from_secs(5)));
        assert!(
            started.elapsed() < Duration::from_secs(5),
            "woken by the end"
        );
        hand_off.join().unwrap();
    }
}
