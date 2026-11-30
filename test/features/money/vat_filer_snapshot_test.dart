// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- a VAT file is stated for the filer the return recorded (1038) and with the facts of the profile row it names. A change of the
// business and a newer profile dated after the filed period leave that return's file byte-identical (and the business as it stands would
// not: the test can fail). The Italian declarant is asked once: the first file keeps the answers as a profile row, the next asks nothing.
// A return filed before 1038 says its facts were not recorded and asks them.
import 'dart:typed_data';

import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/save_vat_filing_file.dart';
import 'package:deskilo/features/money/application/vat_filer_inputs.dart';
import 'package:deskilo/features/money/domain/vat_filing_files.dart';
import 'package:deskilo/features/money/domain/vat_filing_profile.dart';
import 'package:deskilo/features/money/presentation/vat_filing_file_actions.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/vat_filing_profile_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 10, 2, 12);

VatDeclaration _declaration({required String status, VatReturnFiler? filer}) => VatDeclaration(
  id: 'd',
  workspaceId: 'w',
  periodStart: DateTime(2026, 7),
  periodEnd: DateTime(2026, 9, 30),
  status: status,
  lines: const [
    VatDeclarationLine(percent: 19, category: 'S', grossCents: 119000, netCents: 100000, vatCents: 19000, invoiceCount: 1),
  ],
  totalNetCents: 100000,
  totalVatCents: 19000,
  currency: 'EUR',
  invoiceCount: 1,
  createdAt: DateTime.utc(2026, 10, 2),
  filer: filer,
);

class _Saver {
  final files = <String, Uint8List>{};

  Future<String?> call({required Uint8List bytes, required String fileName}) async {
    files[fileName] = bytes;
    return fileName;
  }
}

VatFilingParty _live(String country, {String name = 'Atelier', String vatId = 'DE123456789', String legalId = ''}) => VatFilingParty(
  countryCode: country,
  name: name,
  street: 'Hauptstraße 1',
  postalCode: '10115',
  city: 'Berlin',
  vatId: vatId,
  legalId: legalId,
);

VatReturnFiler _recorded({String? profileId}) => VatReturnFiler(
  recordedAt: DateTime.utc(2026, 10),
  countryCode: 'DE',
  name: 'Atelier',
  street: 'Hauptstraße 1',
  postalCode: '10115',
  city: 'Berlin',
  vatId: 'DE123456789',
  profileId: profileId,
  profileValidFrom: profileId == null ? null : DateTime(2026),
);

final _factsA = VatFilerProfile(validFrom: DateTime(2026), taxOffice: 'Finanzamt Mitte', taxNumber: '1121081508150');
final _factsB = VatFilerProfile(validFrom: DateTime(2026, 10), taxOffice: 'Finanzamt Kreuzberg', taxNumber: '1129081508159');

Workspace _workspace(String country) =>
    Workspace(id: 'w', name: 'Atelier', countryCode: country, currencyCode: 'EUR', timezone: 'Europe/Berlin', inviteCode: 'x');

/// A button that files [declaration] with [save], the profiles of [repo] on.
Future<void> _pumpButton(
  WidgetTester tester, {
  required InMemoryVatFilingProfiles repo,
  required SaveVatFilingFile save,
  required VatDeclaration declaration,
  required String country,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentWorkspaceProvider.overrideWith((ref) async => _workspace(country)),
        enabledFeatureKeysProvider.overrideWithValue({vatFilingProfilesKey}),
        vatFilingProfileRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              // the workspace is read before the button is pressed
              ref.watch(currentWorkspaceProvider);
              return TextButton(
                key: const ValueKey('file'),
                onPressed: () async {
                  final filer = await ref.read(vatFilerSourcesProvider).read();
                  if (context.mounted) await exportVatFilingFile(context, save, declaration, filer: filer);
                },
                child: const Text('file'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

SaveVatFilingFile _save(_Saver saver, VatFilingParty party) =>
    SaveVatFilingFile(saver.call, () => _now, party: party, reference: ActiveTaxReference.current);

void main() {
  group('what a return recorded', () {
    test('a return prepared before 1038 recorded nothing; one after names its row by id and day', () {
      expect(VatReturnFiler.fromJson(const <String, Object?>{}), isNull);
      final f = VatReturnFiler.fromJson({
        'recorded_at': '2026-10-01T00:00:00Z',
        'country_code': 'DE',
        'name': 'Atelier',
        'profile': {'id': 'row-a', 'valid_from': '2026-01-01'},
      })!;
      expect(f.profileId, 'row-a');
      expect(f.profileValidFrom, DateTime(2026));
    });

    test('a profile row holding the Steuernummer asks nothing; without it, the file asks and keeps the answers', () {
      final row = VatFilingProfile(id: 'row-a', countryCode: 'DE', facts: _factsA);
      final decl = _declaration(status: 'prepared');
      VatFilePlan plan(List<VatFilingProfile>? rows) =>
          vatFilePlan(decl, profiles: rows, country: 'DE', asked: const {'taxNumber'}, reference: ActiveTaxReference.current);
      expect(plan([row]).askNothing, isTrue);
      expect(plan([]).askNothing, isFalse);
      expect(plan([]).keepAnswers, isTrue);
      final off = plan(null);
      expect((off.askNothing, off.keepAnswers, off.party), (false, false, null), reason: 'the feature off asks as before');
    });
  });

  testWidgets('a later change of the business and a newer profile leave a filed return\'s file byte-identical', (tester) async {
    final repo = InMemoryVatFilingProfiles();
    final rowA = await repo.save('w', countryCode: 'DE', facts: _factsA, requestId: 'r1');
    final filed = _declaration(status: 'filed', filer: _recorded(profileId: rowA.id));
    // filed with the business and row A as they were
    final first = _Saver();
    await _pumpButton(tester, repo: repo, save: _save(first, _live('DE')), declaration: filed, country: 'DE');
    await tester.tap(find.byKey(const ValueKey('file')));
    await tester.pumpAndSettle();
    // later: the business is renamed, and row B applies from October
    await repo.save('w', countryCode: 'DE', facts: _factsB, requestId: 'r2');
    final again = _Saver();
    await _pumpButton(tester, repo: repo, save: _save(again, _live('DE', name: 'Atelier GmbH')), declaration: filed, country: 'DE');
    await tester.tap(find.byKey(const ValueKey('file')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vat-filing-tax-number')), findsNothing, reason: 'the row holds the Steuernummer: nothing is asked');
    expect(first.files.values.single, again.files.values.single);
    expect(await repo.profiles('w'), hasLength(2), reason: 'nothing is kept for a filed return');
    // the business as it stands would state another file: the snapshot is what keeps it
    final live = _Saver();
    await _save(live, _live('DE', name: 'Atelier GmbH'))(filed, facts: vatFilingFactsOf(_factsA));
    expect(live.files.values.single, isNot(first.files.values.single));
  });

  testWidgets('the Italian declarant is asked once: the answers are kept, the next file asks nothing', (tester) async {
    final repo = InMemoryVatFilingProfiles();
    final saver = _Saver();
    final party = _live('IT', name: 'Spazio Srl', vatId: 'IT01234567890', legalId: '01234567890');
    final decl = _declaration(status: 'prepared');
    await _pumpButton(tester, repo: repo, save: _save(saver, party), declaration: decl, country: 'IT');
    await tester.tap(find.byKey(const ValueKey('file')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('vat-filing-it-cf')), 'RSSMRA80A01H501U');
    await tester.tap(find.byKey(const ValueKey('vat-filing-it-role')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vat-filing-it-ok')));
    await tester.pumpAndSettle();
    final kept = (await repo.profiles('w')).single;
    expect(kept.countryCode, 'IT');
    expect(kept.facts.text(VatFilingFactKeys.declarantFiscalCode), 'RSSMRA80A01H501U');
    expect(kept.facts.validFrom, DateTime(2026, 7), reason: 'from the period\'s first day');
    final firstFile = saver.files.values.single;

    saver.files.clear();
    await _pumpButton(tester, repo: repo, save: _save(saver, party), declaration: decl, country: 'IT');
    await tester.tap(find.byKey(const ValueKey('file')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vat-filing-it-cf')), findsNothing, reason: 'the declarant is asked once');
    expect(saver.files.values.single, firstFile);
    expect(await repo.profiles('w'), hasLength(1), reason: 'nothing more is kept');
  });

  testWidgets('a return filed before its facts were recorded says so and asks them', (tester) async {
    final repo = InMemoryVatFilingProfiles();
    await repo.save('w', countryCode: 'DE', facts: _factsA, requestId: 'r1');
    await _pumpButton(tester, repo: repo, save: _save(_Saver(), _live('DE')), declaration: _declaration(status: 'filed'), country: 'DE');
    await tester.tap(find.byKey(const ValueKey('file')));
    await tester.pumpAndSettle();
    expect(find.textContaining('filed before its facts were recorded'), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-filing-tax-number')), findsOneWidget, reason: 'the facts are confirmed for this file');
  });
}
