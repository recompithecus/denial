// Written by tool/quota_level_font.py.
import 'package:flutter/widgets.dart' show IconData;

// Constants, so that a release build keeps these glyphs of the font.
const _levels = [
  IconData(0xe000, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe001, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe002, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe003, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe004, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe005, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe006, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe007, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe008, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe009, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe00a, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe00b, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe00c, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe00d, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe00e, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe00f, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe010, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe011, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe012, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe013, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
  IconData(0xe014, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),
];

/// "AI" over a bar with [remaining], 0 to 100, in it. The bar is empty only
/// at 0 and full only at 100.
IconData quotaLevelGlyph(double remaining) {
  if (remaining <= 0) return _levels.first;
  if (remaining >= 100) return _levels.last;
  return _levels[(remaining / 5).round().clamp(1, _levels.length - 2)];
}
