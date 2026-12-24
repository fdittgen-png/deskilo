// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart' show BuildContext, Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_language.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/language_words.dart';
import '../../../l10n/app_localizations.dart';
import '../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import 'business_shown.dart';

/// The l10n bundle of a target DOCUMENT language (#496) — what a
/// letter renders with when its reader's language differs from the UI. Throws
/// when the language cannot be fetched: no document is made in another one.
///
/// What the document takes from the business is read before this wait. An
/// action that reads it afterwards asks [wordsForThisBusiness] instead.
Future<AppLocalizations> l10nForLanguage(String language) =>
    loadAppLocalizations(Locale(language));

/// The words of [language] for an action that reads its business only once they
/// are here. Null when it must stop: its page is gone, or the person changed
/// the business, and the document would be half of each. [of] is the business
/// the document's record belongs to; without a record that says so it is the
/// one shown when the wait begins.
Future<AppLocalizations?> wordsForThisBusiness(
  BuildContext context,
  WidgetRef ref,
  String language, {
  String? of,
}) async {
  final business = of ?? ref.read(currentWorkspaceProvider).value?.id;
  final words = await l10nForLanguage(language);
  if (!context.mounted) return null;
  return business == null || showsBusiness(ref, business) ? words : null;
}

/// The words of a letter in [language], which its maker has waited for; '' is
/// the reader's, and refused while the page only stands in English for it.
AppLocalizations letterWordsOf(BuildContext context, String language) {
  if (language.isNotEmpty) return wordsInMemory(language);
  if (AppLanguage.missingOf(context) case final missing?) {
    throw StateError('the reader\'s language "$missing" could not be fetched');
  }
  return context.l10n;
}
