// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- each feature owns the words of its refusal codes. Core keeps the
// families every screen can meet (refusal_text.dart: who may, who you are,
// it already happened, it moved); a feature registers the table of its own
// codes here once, at start, and `knownRefusalText` asks the tables in turn.
// Core names no feature's code.
import '../../l10n/app_localizations.dart';
import 'refusal_action.dart';
import 'trace_logger.dart';

/// The sentence for a refusal [code] a feature owns, with the refusal's
/// [details] (the server's JSON detail, when it said one), or null when the
/// code is not the feature's.
typedef RefusalWords = String? Function(
  AppLocalizations l10n,
  String code,
  String? details,
);

/// The way out of a refusal [code], worded by the feature that owns it (the
/// page of the item a sale was refused for, and what its button says), or null.
typedef RefusalLink = RefusalAction? Function(
  AppLocalizations l10n,
  String code,
  String? details,
);

/// The registered tables, in the order they were registered.
abstract final class FeatureRefusals {
  static final List<RefusalWords> _words = [];
  static final List<RefusalLink> _links = [];

  /// The tables for the pages of an app that is filmed: only the refusals that name people.
  static final List<RefusalWords> _filmed = [];

  /// Adds a feature's table; registering the same function again changes
  /// nothing. [filmed] words the refusals that name people while the app is filmed, and is null for every other.
  static void register(RefusalWords words, {RefusalLink? link, RefusalWords? filmed}) {
    if (!_words.contains(words)) _words.add(words);
    if (filmed != null && !_filmed.contains(filmed)) _filmed.add(filmed);
    if (link != null && !_links.contains(link)) _links.add(link);
  }

  /// The first registered table's sentence for [code]; while the app is filmed ([filming]) the tables for it come first.
  static String? wordsFor(AppLocalizations l10n, String code, String? details, {bool filming = false}) {
    for (final words in [if (filming) ..._filmed, ..._words]) {
      final said = _read(code, details, (known) => words(l10n, code, known));
      if (said != null) return said;
    }
    return null;
  }

  /// The first registered table's way out of [code].
  static RefusalAction? linkFor(
    AppLocalizations l10n,
    String code,
    String? details,
  ) {
    for (final link in _links) {
      final action = _read(code, details, (known) => link(l10n, code, known));
      if (action != null) return action;
    }
    return null;
  }

  /// What a table [says] of a refusal. Details of a shape this app does not know, as a newer server may send them, count
  /// as none: the table then gives its general sentence for [code], and the person still reads one.
  static T? _read<T>(String code, String? details, T? Function(String? details) says) {
    try {
      return says(details);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('refusal', 'details of $code not understood', error: e, stackTrace: st);
      return says(null);
    }
  }
}
