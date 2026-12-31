use super::{SoftwareDimmingRequest, SoftwareDimmingState};
use std::collections::BTreeSet;

/// The controller reads the final level for every request after applying the
/// whole batch. One packet per output therefore answers every pending shell
/// read and reports the final level, even if Settings wrote it several times.
pub(super) fn retain_shell_updates(
    states: &mut Vec<SoftwareDimmingState>,
    requests: &[SoftwareDimmingRequest],
    shell_count: usize,
) {
    let mut sent = BTreeSet::new();
    let mut requests = requests.iter().enumerate();
    states.retain(|state| {
        let (index, request) = requests.next().expect("one state per dimming request");
        let shell = index < shell_count;
        let applied = state.supported && matches!(request, SoftwareDimmingRequest::Set { .. });
        (shell || applied) && sent.insert(state.output)
    });
}

#[cfg(test)]
mod tests {
    use super::super::OutputId;
    use super::*;
    use SoftwareDimmingRequest::{Read, Set};

    fn state(output: OutputId, supported: bool) -> SoftwareDimmingState {
        SoftwareDimmingState {
            output,
            level: 0.4,
            supported,
        }
    }

    #[test]
    fn only_successful_socket_writes_notify_their_own_output() {
        let [a, b, c] = [1, 2, 3].map(OutputId);
        let requests = [
            Read { output: a },
            Set {
                output: b,
                level: 0.4,
            },
            Set {
                output: c,
                level: 0.4,
            },
        ];
        let mut states = vec![state(a, true), state(b, false), state(c, true)];
        retain_shell_updates(&mut states, &requests, 0);
        assert_eq!(states, [state(c, true)]);
    }

    #[test]
    fn mixed_requests_keep_shell_replies_and_publish_each_final_level_once() {
        let [a, b, c] = [1, 2, 3].map(OutputId);
        let requests = [
            Read { output: a },
            Set {
                output: b,
                level: 0.8,
            },
            Set {
                output: b,
                level: 0.4,
            },
            Read { output: c },
            Set {
                output: c,
                level: 0.6,
            },
            Set {
                output: c,
                level: 0.4,
            },
        ];
        let mut states = vec![state(a, false), state(b, true), state(b, true)];
        states.extend([state(c, true); 3]);
        retain_shell_updates(&mut states, &requests, 2);
        assert_eq!(states, [state(a, false), state(b, true), state(c, true)]);
    }
}
