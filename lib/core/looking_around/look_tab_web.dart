// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:web/web.dart' as web;

import '../trace/trace_logger.dart';

const _key = 'deskilo.look.visit.v1';
const _robots = 'meta[name="robots"][data-look]';

/// What the tab keeps of a visit, or null.
String? readLookTab() {
  try {
    return web.window.sessionStorage.getItem(_key);
  } on Object catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'look', 'the tab cannot be read', error: e, stackTrace: st);
    return null;
  }
}

/// Keeps [visit] in the tab; null forgets it. A tab that keeps nothing only loses the visit at a reload.
void writeLookTab(String? visit) {
  try {
    visit == null ? web.window.sessionStorage.removeItem(_key) : web.window.sessionStorage.setItem(_key, visit);
  } on Object catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'look', 'the tab keeps nothing', error: e, stackTrace: st);
  }
}

/// Asks search engines not to list this page, or takes that back.
void keepOutOfSearch({required bool out}) {
  final there = web.document.head?.querySelector(_robots);
  if (!out) return there?.remove();
  if (there != null) return;
  web.document.head?.append(
    web.HTMLMetaElement()
      ..name = 'robots'
      ..content = 'noindex, nofollow'
      ..setAttribute('data-look', ''),
  );
}
