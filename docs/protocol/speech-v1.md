# Denial speech D-Bus contract (`org.denialwm.Speech1`)

Denial dictates through any user-session D-Bus service owning `org.denialwm.Speech`. The shell never opens the microphone or runs a speech model: the keyboard asks the provider to listen, the provider sends words back as signals, and the keyboard types them into the focused field through the normal input-method path. How the provider turns speech into text (on-device models, a server, a fallback order between them) is its own business and its own configuration; nothing in this contract names an engine.

## Bus identity

- **Bus:** session bus
- **Service name:** `org.denialwm.Speech`
- **Object path:** `/org/denialwm/Speech`
- **Interface:** `org.denialwm.Speech1`

## Sessions

- A **session** is one dictation: from `Start` until `Stopped`. A provider runs one session at a time; `Start` during a session fails with `Busy`.
- The provider opens the microphone only during a session and closes it before it sends the session's last `Final`.
- If the bus name that called `Start` leaves the bus, the provider cancels its session.
- Every signal carries the session number `Start` returned. A client ignores signals for other sessions.

## Methods

- `Start(a{sv} options)` -> `(u session)`:
  Starts a session and returns its number (never `0`). Options (all optional; unknown keys are ignored, a known key with a wrong type or value fails with `InvalidArgs`):

  | Key | Type | Meaning |
  | --- | --- | --- |
  | `mode` | `s` | `"automatic"` (default): a `Final` at every pause, until `Stop`, `Cancel` or silence. `"manual"` (press and hold): words show as `Partial`, and exactly one `Final` with all the text comes after `Stop`; no silence stop. `"one-sentence"`: the session ends by itself after the first `Final`. |
  | `language` | `s` | BCP 47 tag (e.g. `"en"`, `"de-CH"`) from `Languages`; empty or absent means `DefaultLanguage`. A language the provider lacks fails the session with error `no-language`. |
  | `model` | `s` | A model `id` from `Models` to try first; absent means the provider's choice for the language. |
  | `partials` | `b` | `false` to receive only `Final`. Default `true`. |
  | `silence_timeout_ms` | `u` | End the session after this long without speech (`"automatic"` and `"one-sentence"`). Default `8000`. |
  | `punctuation` | `b` | Ask for punctuated, cased text (restored by the provider if its model gives none). Default `true`; ignored without the `punctuation` capability. |

- `Stop()` -> `()`:
  Ends the session: the microphone closes, and every phrase heard arrives as `Final`.
- `Cancel()` -> `()`:
  Ends the session and drops the phrase still open. Phrases already sent as `Final` stay where they landed.
- `TranscribeFile(s path, a{sv} options)` -> `(u session)` *(optional, capability `transcribe-file`)*:
  A session over an audio file instead of the microphone. Same options and signals as `Start` (`mode` is ignored); `Progress` reports how far it is.
- `Configure(a{sv})` -> `()` *(optional)*:
  Denial calls this when the provider appears on the bus or the user changes dictation settings. Keys: `"language"` (`s`, becomes `DefaultLanguage`) and `"model"` (`s`, becomes `DefaultModel`). Providers that keep their own defaults may ignore it.
- `DownloadModel(s id)` -> `()` / `RemoveModel(s id)` -> `()` *(optional, capability `model-download`)*:
  Fetch or delete a model listed in `Models`; its `state` and `progress` follow in `PropertiesChanged`.

Method errors use the names `org.denialwm.Speech1.Error.Busy`, `.NotRunning` (`Stop`/`Cancel` with no session), `.InvalidArgs`, `.NotSupported` (an optional method the provider lacks) and `.Failed`.

## Properties

All properties are read-only and emit `org.freedesktop.DBus.Properties.PropertiesChanged` when updated:

| Property | Type | Meaning |
| --- | --- | --- |
| `State` | `s` | `"idle"`, `"starting"` (loading a model), `"listening"`, `"finishing"` (the last text is on its way), or `"transcribing"` (a file). Unrecognized values map to `"idle"`. |
| `Session` | `u` | The running session, `0` when idle. |
| `ActiveEngine` | `s` | Short label of what serves the running session (for example `"moonshine-medium"`); empty when idle. For display only. |
| `Capabilities` | `as` | What this provider does: `listen-automatic`, `listen-manual`, `listen-one-sentence`, `partials`, `level`, `punctuation`, `languages`, `models`, `model-download`, `transcribe-file`. Clients hide what is missing. |
| `Languages` | `as` | BCP 47 tags the provider can transcribe now. |
| `DefaultLanguage` | `s` | The language used when `Start` names none. |
| `Models` | `aa{sv}` | One entry per model: `id` (`s`), `name` (`s`), `languages` (`as`), `state` (`s`: `"ready"`, `"available"` (can be downloaded), `"downloading"`, `"failed"`), and when known `size` (`t`, bytes), `progress` (`d`, 0–1 while downloading), `on_device` (`b`). |
| `DefaultModel` | `s` | The model tried first when `Start` names none; may be empty. |
| `ProviderName` | `s` | Optional provider label (for example `"speechd"`), displayed in Settings. |

## Signals

| Signal | Arguments | Meaning |
| --- | --- | --- |
| `Partial` | `u session, u phrase, s text, a{sv} details` | The words heard so far in a phrase the provider may still change. A later `Partial` or `Final` with the same `phrase` replaces it. |
| `Final` | `u session, u phrase, s text, a{sv} details` | A finished phrase, to insert at the caret. Sent once per phrase; phrases count up from `0`. `text` is one line. |
| `Level` | `u session, d level` | Microphone level, RMS 0.0–1.0, about every 60 ms, for a waveform (capability `level`). |
| `Progress` | `u session, d fraction` | How much of a file is transcribed, 0–1. |
| `EngineChanged` | `u session, s from, s to, s code, s message` | What served the session failed with `code` and `to` took over with the same audio. No words are lost. |
| `Error` | `u session, s code, s message` | The session cannot go on. Sent once, before `Stopped`. |
| `Stopped` | `u session, s reason` | The session ended: `"stopped"`, `"cancelled"`, `"silence"`, `"complete"` (one sentence done, or a file finished) or `"error"`. |

`details` keys (all optional): `engine` (`s`, as `ActiveEngine`), `model` (`s`, a model `id`), `language` (`s`, BCP 47, the detected or chosen language), `start` and `end` (`d`, seconds from the session start). Clients ignore keys they do not know.

## Error codes

`code` in `Error` and `EngineChanged`:

| Code | Meaning |
| --- | --- |
| `mic-unavailable` | The microphone cannot be opened, or it went away. The keyboard says "Microphone access is off". |
| `no-model` | No model is installed for the language. The keyboard says "No speech model installed". |
| `no-language` | The requested language or model is not offered. |
| `engine-unreachable` | A server cannot be reached. |
| `engine-timeout` | A server did not answer in time. |
| `engine-auth` | A server refused the credentials, or they cannot be read. |
| `engine-rate-limited` | A server asked to slow down. |
| `engine-server-error` | A server failed. |
| `engine-failed` | Anything else went wrong in recognition. |

Unrecognized codes are treated as `engine-failed`. `message` is for logs, not for the user.

## Activation and disabling

- Dictation defaults to off. While off, Denial does not activate `org.denialwm.Speech` and shows no microphone key.
- Providers start through D-Bus activation and may exit when idle; a provider holding a model in memory should.
- To replace the default provider (`speechd` from Phonewave), either drop a D-Bus activation file in `~/.local/share/dbus-1/services/org.denialwm.Speech.service` or mask `speechd.service` and run any process owning `org.denialwm.Speech`.

## Notes

Speech Note's D-Bus service (`org.mkiol.Speech`, `dbus/org.mkiol.Speech.xml` in mkiol/dsnote) shows what a full speech-to-text provider exposes. Its speech-to-text surface fits this contract as follows; its text-to-speech and translation surfaces are out of scope.

| Speech Note | speech-v1 |
| --- | --- |
| `SttStartListen2(mode, lang, out_lang, options)` | `Start` with `mode`, `language`, `model`; `out_lang` (translate while transcribing): out of scope |
| `SttStartListen` (deprecated) | `Start` |
| `SttStopListen(task)` | `Stop` |
| `Cancel(task)` | `Cancel` |
| `SttTranscribeFile(file, lang, out_lang, options)` | `TranscribeFile` |
| `SttFileTranscribeProgress`, `SttGetFileTranscribeProgress` | `Progress` signal |
| `SttFileTranscribeFinished` | `Stopped` with `"complete"` |
| `SttIntermediateTextDecoded(text, lang, task)` | `Partial` (`details.language`) |
| `SttTextDecoded(text, lang, task)` | `Final` (`details.language`) |
| `State`, `TaskState`, `ListeningState`, `CurrentTask` | `State`, `Session`; "speech detected" is `Level` |
| `DefaultSttLang`, `DefaultSttModel` (read-write) | `DefaultLanguage`, `DefaultModel`, set through `Configure` |
| `SttLangs`, `SttLangList` | `Languages` |
| `SttModels`, `GetModels(type, lang)` | `Models` |
| Model download (Speech Note's model manager, not on its D-Bus) | `DownloadModel`, `RemoveModel`, `Models[].state` and `progress` |
| `ErrorOccured(code)` (generic, microphone, file source, STT engine) | `Error` with string codes |
| `FeaturesAvailability`, `FeaturesAvailabilityUpdated` | `Capabilities` |
| Restore punctuation (setting, text-restoration model) | `punctuation` option and capability |
| `KeepAliveTask`, `KeepAliveService` | Not needed: a session lives while its caller is on the bus |
| `Reload`, `UpdateSettings`, `SetClientSetting`, `GetClientSetting` | Out of scope: provider configuration |
| `Version` | Out of scope: the interface name carries the version |
| `options`: `text_format` (subtitles, inline timestamps), `sub_*`, `inline_timestamp_*` | Out of scope for dictation; `details.start`/`end` carry timing |
| `options`: `initial_prompt`, `insert_stats`, `clean_text`, `stt_play_beep`, `stt_clear_mic_audio_when_decoding`, `trailing_silence_dur`, `split_into_sentences`, `pinyin_*` | Provider-specific `Start` options, ignored by others |
| `Tts*`, `DefaultTts*`, `TtsLangs`, `TtsModels`, `SttTtsLangList` | Out of scope (text to speech) |
| `Mnt*`, `DefaultMnt*`, `Translations`, `Ttt*` other than punctuation | Out of scope (translation, text tools) |
