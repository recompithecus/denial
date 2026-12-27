import 'shell_icon_drawing.dart';

/// Denial's own line icons, by meaning, `.on` for the one that is on: what `components.glyphs: bare` shows
/// on the surfaces that take nothing from a theme's files
/// (`ShellTrustedControls`), and on what removes something at one tap. They are the shell's: no theme changes them.
///
/// Lucide 1.96.0, ISC, part of it from Feather, MIT; some changed or drawn in
/// the same hand. LINE_ICONS.md names each source, and
/// LICENSES/Lucide-ISC-MIT.txt has the notices.
const Map<String, String> shellLineShapes = {
  'back': '<path d="m15 18-6-6 6-6"/>',
  'blocked':
      '<circle cx="12" cy="12" r="10"/>'
      '<path d="M4.929 4.929 19.07 19.071"/>',
  'bluetooth': '<path d="m7 7 10 10-5 5V2l5 5L7 17"/>',
  'bluetooth-off':
      '<path d="m17 17-5 5V12l-5 5"/>'
      '<path d="m2 2 20 20"/>'
      '<path d="M14.5 9.5 17 7l-5-5v4.5"/>',
  'bluetooth-search':
      '<path d="m7 7 10 10-5 5V2l5 5L7 17"/>'
      '<path d="M20.83 14.83a4 4 0 0 0 0-5.66"/>'
      '<path d="M18 12h.01"/>',
  'clear-all':
      '<path d="m16 22-1-4"/>'
      '<path d="M19 14a1 1 0 0 0 1-1v-1a2 2 0 0 0-2-2h-3a1 1 0 0 1-1-1V4a2 2 0 0 0-4 0v5a1 1 0 0 1-1 1H6a2 2 0 0 0-2 2v1a1 1 0 0 0 1 1"/>'
      '<path d="M19 14H5l-1.973 6.767A1 1 0 0 0 4 22h16a1 1 0 0 0 .973-1.233z"/>'
      '<path d="m8 22 1-4"/>',
  'close':
      '<path d="M18 6 6 18"/>'
      '<path d="m6 6 12 12"/>',
  'collapse': '<path d="m18 15-6-6-6 6"/>',
  'computer':
      '<path d="M18 5a2 2 0 0 1 2 2v8.526a2 2 0 0 0 .212.897l1.068 2.127a1 1 0 0 1-.9 1.45H3.62a1 1 0 0 1-.9-1.45l1.068-2.127A2 2 0 0 0 4 15.526V7a2 2 0 0 1 2-2z"/>'
      '<path d="M20.054 15.987H3.946"/>',
  'confirm': '<path d="M20 6 9 17l-5-5"/>',
  'delete':
      '<path d="M10 11v6"/>'
      '<path d="M14 11v6"/>'
      '<path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6"/>'
      '<path d="M3 6h18"/>'
      '<path d="M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/>',
  'disclosure': '<path d="m9 18 6-6-6-6"/>',
  'edit':
      '<path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"/>'
      '<path d="m15 5 4 4"/>',
  'error':
      '<circle cx="12" cy="12" r="10"/>'
      '<line x1="12" x2="12" y1="8" y2="12"/>'
      '<line x1="12" x2="12.01" y1="16" y2="16"/>',
  'expand': '<path d="m6 9 6 6 6-6"/>',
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
  'folder-remove-from':
      '<path d="M9 13h6"/>'
      '<path d="M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"/>',
  'headphones': '<path d="M3 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a9 9 0 0 1 18 0v7a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3"/>',
  'hide':
      '<path d="M10.733 5.076a10.744 10.744 0 0 1 11.205 6.575 1 1 0 0 1 0 .696 10.8 10.8 0 0 1-1.444 2.49"/>'
      '<path d="M14.084 14.158a3 3 0 0 1-4.242-4.242"/>'
      '<path d="M17.479 17.499a10.75 10.75 0 0 1-15.417-5.151 1 1 0 0 1 0-.696 10.75 10.75 0 0 1 4.446-5.143"/>'
      '<path d="m2 2 20 20"/>',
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
  'key':
      '<path d="M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z"/>'
      '<circle cx="16.5" cy="7.5" r=".5" fill="currentColor"/>',
  'key-backspace':
      '<path d="M10 5a2 2 0 0 0-1.344.519l-6.328 5.74a1 1 0 0 0 0 1.481l6.328 5.741A2 2 0 0 0 10 19h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2z"/>'
      '<path d="m12 9 6 6"/>'
      '<path d="m18 9-6 6"/>',
  'key-next':
      '<path d="M17 12H3"/>'
      '<path d="m11 18 6-6-6-6"/>'
      '<path d="M21 5v14"/>',
  'keyboard':
      '<path d="M10 8h.01"/>'
      '<path d="M12 12h.01"/>'
      '<path d="M14 8h.01"/>'
      '<path d="M16 12h.01"/>'
      '<path d="M18 8h.01"/>'
      '<path d="M6 8h.01"/>'
      '<path d="M7 16h10"/>'
      '<path d="M8 12h.01"/>'
      '<rect width="20" height="16" x="2" y="4" rx="2"/>',
  'link':
      '<path d="m11 6 1.5-1.5a5 5 0 0 1 8.415 3.51A5 5 0 0 1 19.5 11.5L18 13"/>'
      '<path d="m13 18-1.5 1.5a5 5 0 0 1-8.415-3.51A5 5 0 0 1 4.5 12.5L6 11"/>'
      '<path d="m9 15 6-6"/>',
  'locked':
      '<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 10 0v4"/>',
  'mobile-data':
      '<path d="M2 20h.01"/>'
      '<path d="M7 20v-4"/>'
      '<path d="M12 20v-8"/>'
      '<path d="M17 20V8"/>'
      '<path d="M22 4v16"/>',
  'mouse':
      '<rect x="5" y="2" width="14" height="20" rx="7"/>'
      '<path d="M12 6v4"/>',
  'open-external':
      '<path d="M15 3h6v6"/>'
      '<path d="M10 14 21 3"/>'
      '<path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>',
  'paste':
      '<path d="M12 14h8"/>'
      '<path d="M16 4h2a2 2 0 0 1 2 2v2.37"/>'
      '<path d="m17 17 3-3-3-3"/>'
      '<path d="M8 4H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-.37"/>'
      '<rect x="8" y="2" width="8" height="4" rx="1"/>',
  'permissions': '<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/>',
  'person':
      '<circle cx="12" cy="8" r="5"/>'
      '<path d="M20 21a8 8 0 0 0-16 0"/>',
  'phone-device':
      '<rect x="6" y="2" width="12" height="20" rx="2" ry="2"/>'
      '<path d="M12 18h.01"/>',
  'power':
      '<path d="M12 2v10"/>'
      '<path d="M18.4 6.6a9 9 0 1 1-12.77.04"/>',
  'radio-blocked':
      '<path d="M2 9.9a8.6 8.6 0 0 1 1.3-1"/>'
      '<path d="M8.7 8a8.6 8.6 0 0 1 3.9 1.6"/>'
      '<path d="M4.2 13.65a4.5 4.5 0 0 1 1.2-.7"/>'
      '<path d="M6.6 17.2h.01"/>'
      '<path d="M2.6 3.6 12.9 20"/>'
      '<rect x="16" y="3" width="6" height="18" rx="3"/>'
      '<circle cx="19" cy="17.6" r="1.3" fill="currentColor" stroke="none"/>',
  'remove': '<path d="M5 12h14"/>',
  'risk':
      '<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/>'
      '<path d="M12 8v4"/>'
      '<path d="M12 16h.01"/>',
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
  'review-details':
      '<path d="M21 5H3"/>'
      '<path d="M10 12H3"/>'
      '<path d="M10 19H3"/>'
      '<circle cx="17" cy="15" r="3"/>'
      '<path d="m21 19-1.9-1.9"/>',
  'scan-stop':
      '<rect x="6" y="6" width="12" height="12" rx="2" fill="currentColor"/>',
  'scanning':
      '<path d="M19.07 4.93A10 10 0 0 0 6.99 3.34"/>'
      '<path d="M4 6h.01"/>'
      '<path d="M2.29 9.62a10 10 0 1 0 19.02-1.27"/>'
      '<path d="M16.24 7.76a6 6 0 1 0-8.01 8.91"/>'
      '<path d="M12 18h.01"/>'
      '<path d="M17.99 11.66a6 6 0 0 1-2.22 5.01"/>'
      '<circle cx="12" cy="12" r="2"/>'
      '<path d="m13.41 10.59 5.66-5.66"/>',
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
  'share':
      '<circle cx="18" cy="5" r="3"/>'
      '<circle cx="6" cy="12" r="3"/>'
      '<circle cx="18" cy="19" r="3"/>'
      '<path d="M8.59 13.51 15.42 17.49"/>'
      '<path d="M15.41 6.51 8.59 10.49"/>',
  'sign-in':
      '<path d="m10 17 5-5-5-5"/>'
      '<path d="M15 12H3"/>'
      '<path d="M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4"/>',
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
  'take-off':
      '<circle cx="12" cy="12" r="10"/>'
      '<path d="M8 12h8"/>',
  'trusted':
      '<path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76"/>'
      '<path d="m16 9-5.5 5.5L8 12"/>',
  'trusted.on':
      '<path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76z"/>'
      '<path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76zM15.328 8.328L10.5 13.156L8.672 11.328A0.95 0.95 0 0 0 7.328 12.672L9.828 15.172A0.95 0.95 0 0 0 11.172 15.172L16.672 9.672A0.95 0.95 0 0 0 15.328 8.328z" fill="currentColor" stroke="none"/>',
  'unlink':
      '<path d="m11 6 1.5-1.5a5 5 0 0 1 8.415 3.51A5 5 0 0 1 19.5 11.5L18 13"/>'
      '<path d="m13 18-1.5 1.5a5 5 0 0 1-8.415-3.51A5 5 0 0 1 4.5 12.5L6 11"/>'
      '<path d="M17 20v2"/>'
      '<path d="M2 7h2"/>'
      '<path d="M20 17h2"/>'
      '<path d="M7 2v2"/>',
  'unlocked':
      '<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 9.9-1"/>',
  'warning':
      '<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"/>'
      '<path d="M12 9v4"/>'
      '<path d="M12 17h.01"/>',
  'website':
      '<circle cx="12" cy="12" r="10"/>'
      '<path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/>'
      '<path d="M2 12h20"/>',
  'wifi':
      '<circle cx="12" cy="19.6" r="1.7" fill="currentColor" stroke="none"/>'
      '<path d="M8.5 16.429a5 5 0 0 1 7 0"/>'
      '<path d="M5 12.859a10 10 0 0 1 14 0"/>'
      '<path d="M2 8.82a15 15 0 0 1 20 0"/>',
  'wifi-fair':
      '<circle cx="12" cy="19.6" r="1.7" fill="currentColor" stroke="none"/>'
      '<path d="M8.5 16.429a5 5 0 0 1 7 0"/>'
      '<path d="M5 12.859a10 10 0 0 1 14 0" opacity=".45"/>'
      '<path d="M2 8.82a15 15 0 0 1 20 0" opacity=".45"/>',
  'wifi-managed':
      '<path d="M10 12h4"/>'
      '<path d="M10 8h4"/>'
      '<path d="M14 21v-3a2 2 0 0 0-4 0v3"/>'
      '<path d="M6 10H4a2 2 0 0 0-2 2v7a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-2"/>'
      '<path d="M6 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16"/>',
  'wifi-not-found':
      '<path d="M2 8.82a15 15 0 0 1 20 0"/>'
      '<path d="M5 12.859a10 10 0 0 1 9-2.66"/>'
      '<path d="M8.5 16.429a5 5 0 0 1 3.5-1.429"/>'
      '<path d="M12 20h.01"/>'
      '<path d="m16.5 15.5 5 5"/>'
      '<path d="m21.5 15.5-5 5"/>',
  'wifi-off':
      '<path d="M12 20h.01"/>'
      '<path d="M8.5 16.429a5 5 0 0 1 7 0"/>'
      '<path d="M5 12.859a10 10 0 0 1 5.17-2.69"/>'
      '<path d="M19 12.859a10 10 0 0 0-2.007-1.523"/>'
      '<path d="M2 8.82a15 15 0 0 1 4.177-2.643"/>'
      '<path d="M22 8.82a15 15 0 0 0-11.288-3.764"/>'
      '<path d="m2 2 20 20"/>',
  'wifi-weak':
      '<circle cx="12" cy="19.6" r="1.7" fill="currentColor" stroke="none"/>'
      '<path d="M8.5 16.429a5 5 0 0 1 7 0" opacity=".45"/>'
      '<path d="M5 12.859a10 10 0 0 1 14 0" opacity=".45"/>'
      '<path d="M2 8.82a15 15 0 0 1 20 0" opacity=".45"/>',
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
