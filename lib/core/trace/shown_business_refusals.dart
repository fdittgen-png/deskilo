// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refusals of showing a made-up business to visitors, in words: each reason the server gives under its code, and for the file
// of a scenario the part that is wrong.
import 'dart:convert';

import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';

/// The sentence of a refusal about a shown business, by the reason in its details; null for any other error and for a reason this
/// app does not know.
String? shownBusinessRefusalText(AppLocalizations l10n, Object error) {
  if (serverErrorCode(error) != DkCode.dkr37) return null;
  final told = _told(serverErrorDetails(error) ?? '');
  return switch (told) {
    {'reason': 'scenario', 'part': final String part} => _fileText(l10n, part),
    {'reason': 'unknown_business'} => l10n.refusalRestUnknown,
    {'reason': 'not_a_test'} => l10n.refusalLookNotATest,
    {'reason': 'not_at_rest'} => l10n.refusalLookNotAtRest,
    {'reason': 'not_in_scenario'} => l10n.refusalLookNotInScenario,
    {'reason': 'real_person', 'left': final List<Object?> left} => _realPersonText(l10n, left),
    {'reason': 'other_server'} => l10n.refusalLookOtherServer,
    {'reason': 'nobody_lends'} => l10n.refusalLookNobodyLends,
    {'reason': 'runs_the_server'} => l10n.refusalLookRunsTheServer,
    _ => null,
  };
}

/// What is wrong with the file of a scenario, by the [part] the server names; a part this app does not know is the whole file.
String _fileText(AppLocalizations l10n, String part) => switch (part) {
  'key' => l10n.refusalLookFileKey,
  'country' => l10n.refusalLookFileCountry,
  'currency' => l10n.refusalLookFileCurrency,
  'time_zone' => l10n.refusalLookFileZone,
  'language' => l10n.refusalLookFileLanguage,
  'days' => l10n.refusalLookFileDays,
  'businesses' => l10n.refusalLookFileBusinesses,
  'business_names' => l10n.refusalLookFileNames,
  'words' => l10n.refusalLookFileWords,
  'shown_business_missing' => l10n.refusalLookFileShownMissing,
  _ => l10n.refusalLookFileFormat,
};

/// How many entries hold an address of a real person, and in which tables: that is where the operator has to look.
String _realPersonText(AppLocalizations l10n, List<Object?> left) {
  final tables = [
    for (final entry in left)
      if (entry case {'table': final String table, 'count': final num count}) (table: table, count: count.toInt()),
  ];
  return l10n.refusalLookRealPerson(
    tables.fold(0, (sum, t) => sum + t.count),
    [for (final t in tables) '${t.table} (${t.count})'].join(', '),
  );
}

/// The [details] as the object they are, or nothing.
Map<String, Object?> _told(String details) {
  try {
    final told = jsonDecode(details);
    return told is Map<String, Object?> ? told : const {};
  } on FormatException {
    return const {};
  }
}
