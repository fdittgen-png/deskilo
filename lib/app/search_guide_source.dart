// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — the guide among what search finds: the sections whose heading or
// text holds the words typed, from the index the help screen reads (one per
// language, kept), each under its chapter. Offered to everyone, as the help
// itself is; a section opens the help at it through the address a help
// link opens (`/help?anchor=…&topic=…`), the anchor naming the exact
// heading, the topic the heading itself when the guide gives it no anchor.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../features/help/domain/guide_index.dart';
import '../features/help/providers/help_providers.dart';
import '../features/search/domain/search_result.dart';

/// The guide in the reader's language, as a search source.
SearchSource guideSearchSource(BuildContext context, WidgetRef ref) =>
    _GuideSource(
      ref,
      Localizations.localeOf(context).languageCode,
      context.l10n.searchKindGuide,
    );

/// The address that opens the help at [section].
@visibleForTesting
String guideRoute(GuideSection section) => Uri(
  path: '/help',
  queryParameters: {'anchor': ?section.anchor, 'topic': section.title},
).toString();

class _GuideSource implements SearchSource {
  _GuideSource(this._ref, this._languageCode, this._what);

  final WidgetRef _ref;
  final String _languageCode;

  /// "Guide", in the reader's language.
  final String _what;

  /// The most sections one search gives (the run keeps fewer).
  static const int _limit = 12;

  @override
  String get id => 'guide';

  @override
  Future<List<SearchResult>> search(String query) async {
    final index = await _ref.read(guideIndexProvider(_languageCode).future);
    final found = <SearchResult>[];
    final seen = <int>{};
    // Lazy: the scan stops at the last section shown.
    for (final m in index.search(query)) {
      if (!seen.add(m.section.ordinal)) continue;
      found.add(
        SearchResult(
          id: 'guide:$_languageCode:${m.section.ordinal}',
          kind: SearchKind.guide,
          source: id,
          title: m.section.title,
          where: '$_what · ${index.headingOf(index.chapterOf(m.section)).title}',
          route: guideRoute(m.section),
        ),
      );
      if (found.length == _limit) break;
    }
    return found;
  }
}
