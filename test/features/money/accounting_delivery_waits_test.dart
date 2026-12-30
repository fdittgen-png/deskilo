// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A delivery the database held back because the server part of the connection
// is older than itself: the transfers say in the person's language that it
// waits, why, and what to do. The server's own words are never shown for it;
// every other error keeps the words it came with.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/accounting_connection.dart';
import 'package:deskilo/features/money/presentation/widgets/accounting_transfers_list.dart';
import 'package:deskilo/features/money/providers/accounting_connection_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// What `record_accounting_delivery` stores on such an entry.
const _held =
    'This entry waits until the server part of this connection (accounting-connect) has been updated. '
    'Nothing was sent. After that, deliver the period again. [older_accounting_connect]';

/// The server's answer for a closed day of the till that ended with [error].
AccountingTransfers _transfers(String error) => AccountingTransfers.fromJson({
  'files': const <Object>[],
  'deliveries': [
    {
      'id': 'd-1',
      'target_id': 'xero',
      'connection_id': 'c-1',
      'document_kind': 'till_day',
      'document_id': 'z-1',
      'document_number': 'Z-7',
      'event_date': '2026-12-12',
      'payload_sha256': 'a' * 64,
      'status': 'failed',
      'error': error,
    },
  ],
});

/// Opens the transfers in [language] and answers what the entry's line says.
Future<String> _said(WidgetTester tester, String language, String error) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 28, 9))), realClockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 28, 9))),
        accountingTransfersProvider.overrideWith((ref, key) async => _transfers(error)),
      ],
      child: MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: AccountingTransfersList(workspaceId: 'ws-1', memberNames: {}, manage: false),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.widget<Text>(find.byKey(const ValueKey('acct-delivery-state-d-1'))).data!;
}

void main() {
  const told = {
    'en': ['Waiting for an update', 'Nothing was sent. Once the operator has updated it, deliver the period again.'],
    'de': ['Wartet auf ein Update', 'Es wurde nichts gesendet.'],
    'fr': ["En attente d'une mise à jour", "Rien n'a été envoyé."],
    'es': ['A la espera de una actualización', 'No se ha enviado nada.'],
    'it': ['In attesa di un aggiornamento', 'Non è stato inviato nulla.'],
  };
  for (final MapEntry(key: language, value: words) in told.entries) {
    testWidgets('an entry that waits for the server part says so in $language', (tester) async {
      final said = await _said(tester, language, _held);
      for (final word in words) {
        expect(said, contains(word));
      }
      expect(said, isNot(contains('older_accounting_connect')));
      expect(said, isNot(contains('This entry waits')));
    });
  }

  testWidgets('another refusal keeps its state and the words of the system', (tester) async {
    final said = await _said(tester, 'en', 'unmapped: account cash');
    expect(said, contains('Refused · unmapped: account cash'));
  });
}
