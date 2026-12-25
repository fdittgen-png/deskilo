// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- the words of a language beside the one on the page: a preview, a letter to somebody who reads another
// language, a design made for each of them. On the web a language is fetched when it is first asked for. A page that shows
// such words waits for the providers here (`readsStandIn`: progress, or the failure with Try again) and then reads them
// with [wordsInMemory].
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../l10n/app_localizations.dart';

part 'language_words.g.dart';

/// The words of [language], fetched when they are not in memory; there at once when they are.
@riverpod
FutureOr<AppLocalizations> languageWords(Ref ref, String language) {
  final locale = Locale(language);
  return loadedAppLocalizations(locale) ?? loadAppLocalizations(locale);
}

/// The words of every language of the app: for a page that finds a stored text again whatever language it was written in,
/// or that works in all of them.
@riverpod
FutureOr<List<AppLocalizations>> everyLanguageWords(Ref ref) => _inMemory() ?? loadEveryLanguage();

/// The words of every language of the app, fetched where they are not in memory. Throws when one cannot be fetched.
Future<List<AppLocalizations>> loadEveryLanguage() => [
  for (final locale in AppLocalizations.supportedLocales) loadAppLocalizations(locale),
].wait;

/// The words of every language, or null while one is not in memory.
List<AppLocalizations>? _inMemory() {
  final loaded = [for (final locale in AppLocalizations.supportedLocales) ?loadedAppLocalizations(locale)];
  return loaded.length == AppLocalizations.supportedLocales.length ? loaded : null;
}

/// The words of [language], which the caller has waited for. Throws when it has not: words of another language never stand
/// in for them.
AppLocalizations wordsInMemory(String language) =>
    loadedAppLocalizations(Locale(language)) ??
    (throw StateError('the language "$language" was not waited for'));
