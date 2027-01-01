// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1305 S2 — a refusal is not a fault, and every guarded action says which
// refusal it met.
//
// Four families any screen can hit — no permission, no session, already
// decided by someone else, changed in the meantime — each get one
// sentence at runGuarded, the single point every guarded action passes
// through. A failure outside them keeps its caller's own text: a
// mis-classified fault is worse than a generic one.
//
// The substrings are server sentences, so they are PINNED: each must still
// be raised by some migration. A refusal reworded in SQL would otherwise
// drop silently back to "Something went wrong".
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/core/trace/sample_data_refusals.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _generic = 'Something went wrong. Please try again.';

Future<void> _pumpGuarded(WidgetTester tester, Exception thrown) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => runGuarded(
              context,
              domain: 'test',
              message: 'thing failed',
              errorText: _generic,
              action: () async => throw thrown,
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

PostgrestException _pg(String message, {String? code}) =>
    PostgrestException(message: message, code: code);

void main() {
  group('the families', () {
    test('a permission refusal, by its code (#3821) or Postgres\'s words', () {
      for (final m in [
        'not an admin of this workspace',
        'only owners may invite admins',
        'only workspace settings managers may change the wording',
      ]) {
        expect(knownRefusalOf(_pg(m, code: DkCode.dkn01)), KnownRefusal.permission,
            reason: m);
        // The sentence alone is no longer read: the code decides.
        expect(knownRefusalOf(_pg(m)), isNull, reason: m);
      }
      expect(
          knownRefusalOf(_pg(
              'new row violates row-level security policy for table "fee_bands"')),
          KnownRefusal.permission);
      expect(knownRefusalOf(_pg('permission denied for table x', code: PgCode.insufficientPrivilege)),
          KnownRefusal.permission);
    });

    test('a workspace that handles data requests itself (#3278, 42501)', () {
      // The server's own words ride a 42501, so it is read before the generic
      // permission refusal: a member told "not allowed" would not know to file
      // a rights request.
      final e = _pg('privacy_self_service_off: file a rights request instead',
          code: PgCode.insufficientPrivilege);
      expect(knownRefusalOf(e), KnownRefusal.privacySelfServiceOff);
      expect(knownRefusalText(englishL10n, e), englishL10n.privacySelfServiceOff);
      expect(englishL10n.privacySelfServiceOff, contains('rights request'));
      // An ordinary 42501 stays a permission refusal.
      expect(knownRefusalOf(_pg('permission denied for table x', code: PgCode.insufficientPrivilege)),
          KnownRefusal.permission);
    });

    test('a session that ended', () {
      expect(knownRefusalOf(_pg('not authenticated')), KnownRefusal.session);
      expect(knownRefusalOf(const AuthException('JWT expired')),
          KnownRefusal.session);
    });

    test('a locked currency or country (#2332, DK423)', () {
      final e = _pg('money_locale_locked: the currency and the country are '
          'fixed once this space has issued a document or recorded money',
          code: DkCode.dk423);
      expect(knownRefusalOf(e), KnownRefusal.moneyLocaleLocked);
      expect(knownRefusalText(englishL10n, e), contains('currency and the country'));
    });

    test('an accounting connection explains its own refusals (#2370, DKA01-03)', () {
      // #4413 -- the accounting connection's words are money's, not a core family.
      expect(knownRefusalText(englishL10n, _pg('already connected', code: DkCode.dka01)),
          englishL10n.refusalChangedMeanwhile);
      final closed = _pg('this connection has delivered: revoke it and connect again', code: DkCode.dka02);
      expect(knownRefusalOf(closed), isNull);
      expect(knownRefusalText(englishL10n, closed), contains('Revoke it and connect again'));
      final value = _pg('paste the whole token', code: DkCode.dka03);
      expect(knownRefusalText(englishL10n, value), englishL10n.refusalAccountingValue);
      expect(knownRefusalText(englishL10n, value), contains('check the token'));
      // The codes are the server's: the migration still raises each.
      final sql = File('supabase/migrations/0595_accounting_connections.sql').readAsStringSync();
      for (final code in [DkCode.dka01, DkCode.dka02, DkCode.dka03]) {
        expect(sql, contains("errcode = '$code'"), reason: code);
      }
    });

    test('two records that cannot be joined say who has to do it', () {
      String? words(String code, [String? details]) =>
          knownRefusalText(englishL10n, PostgrestException(message: 'x', code: code, details: details));
      expect(words(DkCode.dku22, '{"reasons": ["own_record"]}'), englishL10n.recordsJoinOwnRecord);
      expect(words(DkCode.dku22, '{"reasons": ["details_not_seen", "teaches"]}'), englishL10n.recordsJoinDetailsNotSeen);
      expect(words(DkCode.dku22, '{"reasons": ["vat_id"]}'), englishL10n.recordsJoinRefused);
      expect(words(DkCode.dku23), englishL10n.recordsJoinChanged);
      expect(words(DkCode.dku24), englishL10n.recordsJoinUsed);
    });

    test('a further VAT number of a customer that is not kept says why (DKU25)', () {
      PostgrestException refused(String detail) => PostgrestException(message: 'refused', code: DkCode.dku25, details: detail);
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        expect(knownRefusalText(l10n, refused('country')), l10n.refusalVatNumberCountry);
        expect(knownRefusalText(l10n, refused('first')), l10n.refusalVatNumberFirst);
      }
    });

    test('records still under retention: nothing was deleted (#2571, DKE01)', () {
      final kept = _pg('retention: the books of this space are kept until 2036-12-31', code: DkCode.dke01);
      expect(knownRefusalOf(kept), KnownRefusal.retentionKept);
      expect(knownRefusalText(englishL10n, kept), contains('Nothing was deleted'));
      // The code is the server's: the migration still raises it.
      final sql = File('supabase/migrations/0604_retention_disposition.sql').readAsStringSync();
      expect(sql, contains("errcode = '${DkCode.dke01}'"));
    });

    test('a bank statement explains its own refusals (#2380, DKB01-03)', () {
      final decided = _pg('this movement already settles an invoice', code: DkCode.dkb01);
      // #4413 -- the bank's words are money's, not a core family.
      expect(knownRefusalOf(decided), isNull);
      expect(knownRefusalText(englishL10n, decided), contains('decided meanwhile'));
      expect(knownRefusalText(englishL10n, _pg('money out settles no invoice', code: DkCode.dkb02)),
          englishL10n.refusalBankLineRefused);
      expect(knownRefusalText(englishL10n, _pg('too many movements', code: DkCode.dkb03)),
          englishL10n.refusalBankFileRefused);
      // The codes are the server's: the migration still raises each.
      final sql = File('supabase/migrations/0603_bank_statements.sql').readAsStringSync();
      for (final code in [DkCode.dkb01, DkCode.dkb02, DkCode.dkb03]) {
        expect(sql, contains("errcode = '$code'"), reason: code);
      }
    });

    test('a rate on issued invoices changes by law (#2356, DKV01)', () {
      final e = _pg('vat_rate_versioned: Standard 20 % is on issued invoices; '
          'change it by law from a date', code: DkCode.dkv01);
      expect(knownRefusalOf(e), KnownRefusal.vatRateVersioned);
      expect(knownRefusalText(englishL10n, e), contains('Change by law'));
      // The code is the server's: some migration still raises it.
      final raised = Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .any((f) => f.readAsStringSync().contains("errcode = '${DkCode.dkv01}'"));
      expect(raised, isTrue);
    });

    test('already decided, and changed meanwhile, by their codes (#3811)',
        () {
      expect(knownRefusalOf(_pg('already decided', code: DkCode.dkd01)),
          KnownRefusal.alreadyDecided);
      expect(knownRefusalOf(_pg('you already decided this event', code: DkCode.dkd01)),
          KnownRefusal.alreadyDecided);
      expect(knownRefusalOf(_pg('invoice is voided', code: DkCode.dki03)),
          KnownRefusal.changedMeanwhile);
      // #4674 — a request id reused for another request (1087)
      expect(knownRefusalOf(_pg('this request id already holds another request', code: DkCode.dkg30)),
          KnownRefusal.changedMeanwhile);
      expect(knownRefusalOf(_pg('the billing rules changed since they were read', code: DkCode.dk409)),
          KnownRefusal.changedMeanwhile);
      // The sentence alone is no longer read: the code decides.
      expect(knownRefusalOf(_pg('invoice is voided')), isNull);
    });

    test('a request id sent again by someone else has words of its own, and leaves an act unconfirmed (#4456)', () {
      final other = _pg('this request id was sent by someone else', code: DkCode.dkg31);
      expect(knownRefusalOf(other), KnownRefusal.requestOfAnother);
      expect(knownRefusalText(englishL10n, other), contains('sent by someone else'));
      expect(requestHeldElsewhere(other), isTrue);
      expect(requestHeldElsewhere(_pg('this request id was already used for a different request', code: DkCode.dkg30)), isTrue);
      expect(requestHeldElsewhere(_pg('moved', code: DkCode.dkl10)), isFalse);
      expect(requestHeldElsewhere(StateError('boom')), isFalse);
    });

    test('anything else is not a known refusal', () {
      expect(knownRefusalOf(_pg('duplicate key value')), isNull);
      expect(knownRefusalOf(StateError('boom')), isNull);
      expect(knownRefusalText(englishL10n, StateError('boom')), isNull);
    });
  });

  testWidgets('a guarded action refused for a permission says so instead of '
      '"try again"', (tester) async {
    await _pumpGuarded(
        tester, _pg('not an admin of this workspace', code: DkCode.dkn01));
    expect(find.textContaining('do not have the permission'), findsOneWidget);
    expect(find.text(_generic), findsNothing);
  });

  testWidgets('an unknown failure keeps its caller\'s text', (tester) async {
    await _pumpGuarded(tester, _pg('duplicate key value violates unique'));
    expect(find.text(_generic), findsOneWidget);
  });

  test('every pinned substring is still raised by a migration', () {
    final sql = Directory('supabase/migrations')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .map((f) => f.readAsStringSync().toLowerCase())
        .join('\n');
    // Postgres raises this one itself; no migration writes it.
    const postgresOwn = {'violates row-level security policy', 'jwt expired'};
    final missing = [
      for (final s in [
        ...permissionRefusalSubstrings,
        ...sessionRefusalSubstrings,
        ...privacySelfServiceOffSubstrings,
        sampleDataStaysTest,
      ])
        if (!postgresOwn.contains(s) && !sql.contains(s)) s,
    ];
    expect(missing, isEmpty,
        reason: 'no migration raises these any more — reword the substring '
            'to match the server, or remove it:\n${missing.join('\n')}');
  });
}
