import 'shell_icon_drawing.dart';

/// Denial's own line icons, by meaning: what `components.glyphs: bare` shows
/// on the surfaces that take nothing from a theme's files
/// (`ShellTrustedControls`). They are the shell's: no theme changes them.
///
/// Lucide 1.96.0, ISC, part of it from Feather, MIT; `restart` is drawn in
/// the same hand. LINE_ICONS.md names each source, and
/// LICENSES/Lucide-ISC-MIT.txt has the notices.
const Map<String, String> shellLineShapes = {
  'back': '<path d="m15 18-6-6 6-6"/>',
  'close':
      '<path d="M18 6 6 18"/>'
      '<path d="m6 6 12 12"/>',
  'confirm': '<path d="M20 6 9 17l-5-5"/>',
  'disclosure': '<path d="m9 18 6-6-6-6"/>',
  'error':
      '<circle cx="12" cy="12" r="10"/>'
      '<line x1="12" x2="12" y1="8" y2="12"/>'
      '<line x1="12" x2="12.01" y1="16" y2="16"/>',
  'fingerprint':
      '<path d="M12 10a2 2 0 0 0-2 2c0 1.02-.1 2.51-.26 4"/>'
      '<path d="M14 13.12c0 2.38 0 6.38-1 8.88"/>'
      '<path d="M17.29 21.02c.12-.6.43-2.3.5-3.02"/>'
      '<path d="M2 12a10 10 0 0 1 18-6"/>'
      '<path d="M2 16h.01"/>'
      '<path d="M21.8 16c.2-2 .131-5.354 0-6"/>'
      '<path d="M5 19.5C5.5 18 6 15 6 12a6 6 0 0 1 .34-2"/>'
      '<path d="M8.65 22c.21-.66.45-1.32.57-2"/>'
      '<path d="M9 6.8a6 6 0 0 1 9 5.2v2"/>',
  'go':
      '<path d="M5 12h14"/>'
      '<path d="m12 5 7 7-7 7"/>',
  'hibernate':
      '<path d="m10 20-1.25-2.5L6 18"/>'
      '<path d="M10 4 8.75 6.5 6 6"/>'
      '<path d="m14 20 1.25-2.5L18 18"/>'
      '<path d="m14 4 1.25 2.5L18 6"/>'
      '<path d="m17 21-3-6h-4"/>'
      '<path d="m17 3-3 6 1.5 3"/>'
      '<path d="M2 12h6.5L10 9"/>'
      '<path d="m20 10-1.5 2 1.5 2"/>'
      '<path d="M22 12h-6.5L14 15"/>'
      '<path d="m4 10 1.5 2L4 14"/>'
      '<path d="m7 21 3-6-1.5-3"/>'
      '<path d="m7 3 3 6h4"/>',
  'key-backspace':
      '<path d="M10 5a2 2 0 0 0-1.344.519l-6.328 5.74a1 1 0 0 0 0 1.481l6.328 5.741A2 2 0 0 0 10 19h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2z"/>'
      '<path d="m12 9 6 6"/>'
      '<path d="m18 9-6 6"/>',
  'key-next':
      '<path d="M17 12H3"/>'
      '<path d="m11 18 6-6-6-6"/>'
      '<path d="M21 5v14"/>',
  'locked':
      '<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 10 0v4"/>',
  'paste':
      '<path d="M12 14h8"/>'
      '<path d="M16 4h2a2 2 0 0 1 2 2v2.37"/>'
      '<path d="m17 17 3-3-3-3"/>'
      '<path d="M8 4H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-.37"/>'
      '<rect x="8" y="2" width="8" height="4" rx="1"/>',
  'person':
      '<circle cx="12" cy="8" r="5"/>'
      '<path d="M20 21a8 8 0 0 0-16 0"/>',
  'power':
      '<path d="M12 2v10"/>'
      '<path d="M18.4 6.6a9 9 0 1 1-12.77.04"/>',
  'restart':
      '<path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/>'
      '<path d="M21 3v5h-5"/>'
      '<path d="M12 8v5"/>',
  'restart-shell':
      '<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/>'
      '<path d="M21 3v5h-5"/>'
      '<path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/>'
      '<path d="M8 16H3v5"/>',
  'retry':
      '<path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/>'
      '<path d="M21 3v5h-5"/>',
  'search':
      '<path d="m21 21-4.34-4.34"/>'
      '<circle cx="11" cy="11" r="8"/>',
  'secured':
      '<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/>'
      '<path d="m9 12 2 2 4-4"/>',
  'send':
      '<path d="M22 12H6"/>'
      '<path d="M3.1 5.43a1 1 0 0 1 1.28-1.35l17 7a1 1 0 0 1 0 1.84l-17 7a1 1 0 0 1-1.28-1.35l2.5-5.28a3 3 0 0 0 0-2.58z"/>',
  'service-unavailable':
      '<path d="M10.94 5.274A7 7 0 0 1 15.71 10h1.79a4.5 4.5 0 0 1 4.222 6.057"/>'
      '<path d="M18.796 18.81A4.5 4.5 0 0 1 17.5 19H9A7 7 0 0 1 5.79 5.78"/>'
      '<path d="m2 2 20 20"/>',
  'sign-out':
      '<path d="m16 17 5-5-5-5"/>'
      '<path d="M21 12H9"/>'
      '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/>',
  'sim':
      '<path d="M12 14v4"/>'
      '<path d="M14.172 2a2 2 0 0 1 1.414.586l3.828 3.828A2 2 0 0 1 20 7.828V20a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2z"/>'
      '<path d="M8 14h8"/>'
      '<rect x="8" y="10" width="8" height="8" rx="2"/>',
  'sleep': '<path d="M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401"/>',
  'unlocked':
      '<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 9.9-1"/>',
  'working': '<path d="M21 12a9 9 0 1 1-6.219-8.56"/>',
};

/// The stroke, in units of the 24 grid.
const double shellLineStroke = 1.75;

final Map<String, ShellIconDrawing> _read = {};

/// The line icon that means [meaning], or null.
ShellIconDrawing? shellLineDrawing(String meaning) {
  final shapes = shellLineShapes[meaning];
  return shapes == null
      ? null
      : _read[meaning] ??= ShellIconDrawing.parse(
          '<svg viewBox="0 0 24 24">$shapes</svg>',
        );
}
