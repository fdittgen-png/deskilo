// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page for the day a key got out is read in a hurry. So each key it names is one the code reads or the table of the jobs holds,
// each link on it leads somewhere, each button it names stands in the app, and the runbook leads to it.
import 'dart:io';
import 'dart:ui';

import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _guides = 'docs/guides';
const _page = '$_guides/INCIDENT.md';
const _operations = '$_guides/OPERATIONS.md';

/// The keys [text] names: a word in capitals with an underscore, or a name of the Vault, written as code.
Set<String> keysNamed(String text) => {
  for (final m in RegExp(r'`([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+|deskilo_[a-z_]+)`').allMatches(text)) m[1]!,
};

/// Which of the [keys] stand neither in the [code] nor in the [jobs], the table of the jobs.
Set<String> keysOfNobody(Set<String> keys, Iterable<String> code, String jobs) => {
  for (final key in keys)
    if (!jobs.contains('`$key`') && !code.any((text) => RegExp('\\b$key\\b').hasMatch(text))) key,
};

/// The secrets the [functions] read from their environment, by name. One that is put together out of parts counts with its last part.
Set<String> secretsRead(Iterable<String> functions) => {
  for (final text in functions)
    for (final m in RegExp(r'"([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)*_(?:SECRET|KEY|TOKEN|ACCOUNT|PASSWORD))"').allMatches(text)) m[1]!,
};

/// The anchors of the headings of a guide, as GitHub makes them.
Set<String> _anchors(String text) => {
  for (final m in RegExp(r'^#+ (.+)$', multiLine: true).allMatches(text))
    m[1]!.toLowerCase().replaceAll(RegExp(r'[^\w\- ]'), '').replaceAll(' ', '-'),
};

void main() {
  final page = File(_page).readAsStringSync();
  final operations = File(_operations).readAsStringSync();

  test('each key the page names is in the code or in the table of the jobs', () {
    final code = [
      for (final f in [
        ...filesWithExtension('supabase/functions', '.ts', recursive: true).where((f) => !f.path.endsWith('_test.ts')),
        ...sqlFiles('supabase/migrations'),
        ...filesWithExtension('.github/workflows', '.yml'),
        ...filesWithExtension('scripts', '.py', recursive: true),
      ])
        f.readAsStringSync(),
    ];
    final jobs = operations.split('| Job | Function to deliver |').last.split('\n## ').first;
    final keys = keysNamed(page);
    expect(keys, containsAll(['SUPABASE_SERVICE_ROLE_KEY', 'SUPABASE_ACCESS_TOKEN', 'PUSH_SHARED_SECRET', 'STRIPE_SECRET_KEY']));
    expect(keysOfNobody(keys, code, jobs), isEmpty);
    expect(
      keysOfNobody(keysNamed('`OLD_KEY`, `A_SECRET`, `deskilo_a_secret`, `NO`, A_WORD'), ['env("A_SECRET_2")'], '| `deskilo_a_secret` |'),
      {'OLD_KEY', 'A_SECRET'},
    );
  });

  test('each secret the functions read is on the page or in the table of the jobs', () {
    final jobs = operations.split('| Job | Function to deliver |').last.split('\n## ').first;
    final read = secretsRead([
      for (final f in filesWithExtension('supabase/functions', '.ts', recursive: true))
        if (!f.path.endsWith('_test.ts')) f.readAsStringSync(),
    ]);
    expect(read, containsAll(['SUPABASE_SERVICE_ROLE_KEY', 'MAINTENANCE_SECRET', 'FCM_SERVICE_ACCOUNT', 'CLIENT_SECRET']));
    expect([
      for (final key in read)
        if (!RegExp('`[A-Z_<>]*$key`').hasMatch('$page\n$jobs')) key,
    ], isEmpty, reason: 'whoever does not know which key got out renews them all from this page');
    expect(secretsRead(['env("A_NEW_SECRET") ?? env("A_URL"); // `NOT_A_KEY`']), {'A_NEW_SECRET'});
  });

  test('the runbook leads to the page, and each link of the page leads somewhere', () {
    expect(operations.split('\n## Disaster runbook\n').last.split('\n## ').first, contains('](INCIDENT.md)'));
    final broken = <String>[];
    for (final m in RegExp(r'\]\((?!https?:)([^)#]*)(?:#([^)]*))?\)').allMatches(page)) {
      final file = File(m[1]!.isEmpty ? _page : '$_guides/${m[1]}');
      if (!file.existsSync() || (m[2] != null && !_anchors(file.readAsStringSync()).contains(m[2]))) broken.add(m[0]!);
    }
    expect(broken, isEmpty);
  });

  test('the page names what a person presses in the words of the app', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final words = [
      l10n.tabEvents,
      l10n.payConfigTitle,
      l10n.purchaseOrderMailSettings,
      l10n.acctTargetsTitle,
      l10n.einvoiceConfigTitle,
      l10n.authForgotPassword,
      l10n.membersTitle,
      l10n.memberBadgesTooltip,
      l10n.badgeRevoke,
      l10n.kioskDevicesTitle,
      l10n.devicePairingTitle,
      l10n.devicePairingRevoke,
      l10n.privacyAdminTitle,
      l10n.privacyAdminIncidentTitle,
      l10n.featureMemberDataExportTitle,
      l10n.settingsTitle,
      l10n.instanceOwnerTitle,
      l10n.instanceDelegateWithdraw,
      l10n.instanceClaimButton,
    ];
    List<String> missing(String text, List<String> words) => [
      for (final word in words)
        if (!text.replaceAll(RegExp(r'\s+'), ' ').contains('**$word**')) word,
    ];
    expect(missing(page, words), isEmpty);
    // The way back of a backup ends in the same place: the roles of the installation are in none.
    final restore = operations.split('\n## Restore\n').last.split('\n## ').first;
    expect(missing(restore, [l10n.settingsTitle, l10n.instanceOwnerTitle, l10n.instanceClaimButton]), isEmpty);
  });
}
