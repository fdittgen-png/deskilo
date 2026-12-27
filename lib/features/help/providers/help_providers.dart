// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/guide_index.dart';
import '../presentation/help_assets.dart';

part 'help_providers.g.dart';

/// The compiled help markdown for [languageCode] (see tool/build_help.dart).
/// A seam so widget tests can inject small content instead of decoding the
/// full bundled guide with its screenshots.
@riverpod
Future<String> helpContent(Ref ref, String languageCode) =>
    rootBundle.loadString(helpAssetFor(languageCode));

/// #1016 — anchor -> heading text for [languageCode], compiled from the
/// guide's `<!-- anchor: … -->` comments.
///
/// Never throws: a bundle without the asset (a widget test injecting its
/// own guide) answers an empty map, and the screen falls back to the
/// substring jump that predates anchors.
@riverpod
Future<Map<String, String>> helpAnchors(Ref ref, String languageCode) async {
  try {
    final raw = await rootBundle.loadString(helpAnchorAssetFor(languageCode));
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return {for (final e in decoded.entries) e.key: '${e.value}'};
  } on Object catch (e, st) {
    // A missing anchor map is the documented fallback path — the screen
    // still opens, at the nearest heading — so it is a warning in the
    // trace, not an error, and never a print (#1154).
    TraceLogger.instance.warn(
      'help',
      'anchors unavailable for $languageCode',
      error: e,
      stackTrace: st,
    );
    return const {};
  }
}

/// #4834 — [languageCode]'s guide as an index to search: read once per
/// language and kept (the help screen and the app's search share it).
final guideIndexProvider = FutureProvider.family<GuideIndex, String>(
  (ref, languageCode) async => GuideIndex.parse(
    await ref.watch(helpContentProvider(languageCode).future),
    anchors: await ref.watch(helpAnchorsProvider(languageCode).future),
  ),
  name: 'guideIndexProvider',
);
