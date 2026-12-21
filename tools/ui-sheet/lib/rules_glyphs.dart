// Stand-in outline glyphs for rules card 05: lucide-static 0.460.0 (ISC),
// a 24 grid like the keyboard's own family. Data, copied from the
// design-language mock-up's js/glyphs.js; do not edit by hand.
const Map<String, String> lucide = {
  'sun': r''' <circle cx="12" cy="12" r="4" /> <path d="M12 2v2" /> <path d="M12 20v2" /> <path d="m4.93 4.93 1.41 1.41" /> <path d="m17.66 17.66 1.41 1.41" /> <path d="M2 12h2" /> <path d="M20 12h2" /> <path d="m6.34 17.66-1.41 1.41" /> <path d="m19.07 4.93-1.41 1.41" />''',
  'wifi': r''' <path d="M12 20h.01" /> <path d="M2 8.82a15 15 0 0 1 20 0" /> <path d="M5 12.859a10 10 0 0 1 14 0" /> <path d="M8.5 16.429a5 5 0 0 1 7 0" />''',
  'bluetooth': r''' <path d="m7 7 10 10-5 5V2l5 5L7 17" />''',
  'power':
      r''' <path d="M12 2v10" /> <path d="M18.4 6.6a9 9 0 1 1-12.77.04" />''',
  'lock': r''' <rect width="18" height="11" x="3" y="11" rx="2" ry="2" /> <path d="M7 11V7a5 5 0 0 1 10 0v4" />''',
  'bell': r''' <path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9" /> <path d="M10.3 21a1.94 1.94 0 0 0 3.4 0" />''',
  'palette': r''' <circle cx="13.5" cy="6.5" r=".5" fill="currentColor" /> <circle cx="17.5" cy="10.5" r=".5" fill="currentColor" /> <circle cx="8.5" cy="7.5" r=".5" fill="currentColor" /> <circle cx="6.5" cy="12.5" r=".5" fill="currentColor" /> <path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.555-2.503 5.555-5.554C21.965 6.012 17.461 2 12 2z" />''',
  'puzzle': r''' <path d="M15.39 4.39a1 1 0 0 0 1.68-.474 2.5 2.5 0 1 1 3.014 3.015 1 1 0 0 0-.474 1.68l1.683 1.682a2.414 2.414 0 0 1 0 3.414L19.61 15.39a1 1 0 0 1-1.68-.474 2.5 2.5 0 1 0-3.014 3.015 1 1 0 0 1 .474 1.68l-1.683 1.682a2.414 2.414 0 0 1-3.414 0L8.61 19.61a1 1 0 0 0-1.68.474 2.5 2.5 0 1 1-3.014-3.015 1 1 0 0 0 .474-1.68l-1.683-1.682a2.414 2.414 0 0 1 0-3.414L4.39 8.61a1 1 0 0 1 1.68.474 2.5 2.5 0 1 0 3.014-3.015 1 1 0 0 1-.474-1.68l1.683-1.682a2.414 2.414 0 0 1 3.414 0z" />''',
  'search':
      r''' <circle cx="11" cy="11" r="8" /> <path d="m21 21-4.3-4.3" />''',
  'chevron-right': r''' <path d="m9 18 6-6-6-6" />''',
  'arrow-left': r''' <path d="m12 19-7-7 7-7" /> <path d="M19 12H5" />''',
  'info': r''' <circle cx="12" cy="12" r="10" /> <path d="M12 16v-4" /> <path d="M12 8h.01" />''',
};

/// The keyboard's glyphs, copied from osk_glyphs.dart (`_shapes`): path and
/// whether it fills (only Shift's arrow, while on, in the accent).
String _shift(num top, num shoulder, num bottom) =>
    'M12 $top L4.5 $shoulder L8.5 $shoulder L8.5 $bottom L15.5 $bottom L15.5 $shoulder L19.5 $shoulder Z';

final Map<String, List<(String, bool)>> oskGlyphs = {
  'Shift': [(_shift(4.5, 12.5, 19), false)],
  'Shift, on': [(_shift(4.5, 12.5, 19), true)],
  'Caps lock': [(_shift(3.5, 11.5, 16), true), ('M8.5 20 L15.5 20', false)],
  'Backspace': [
    (
      'M9 5.5 L19 5.5 A2 2 0 0 1 21 7.5 L21 16.5 A2 2 0 0 1 19 18.5 L9 18.5 L3 12 Z',
      false,
    ),
    ('M12.5 9.5 L17.5 14.5', false),
    ('M17.5 9.5 L12.5 14.5', false),
  ],
  'Enter': [
    ('M19 6.5 L19 11.5 A2 2 0 0 1 17 13.5 L5.5 13.5', false),
    ('M9.5 9.5 L5.5 13.5 L9.5 17.5', false),
  ],
};
