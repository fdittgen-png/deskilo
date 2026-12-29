// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the seller reads about a delivered invoice, and what the inbox says of a second invoice with one number.
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/linked_invoice_delivery.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_became_note.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_invoice_words.dart';
import 'package:deskilo/features/money/providers/linked_invoice_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows the note of a delivery that [became] this.
Future<void> _show(WidgetTester tester, LinkedBecame? became, {String reason = ''}) => tester.pumpWidget(
  ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: LinkedBecameNote(
          business: 'Atelier Plume',
          delivery: LinkedInvoiceDelivery(
            DateTime.utc(2026, 12),
            became: became,
            refusedOn: reason.isEmpty ? null : DateTime(2026, 12, 3),
            refusedReason: reason,
          ),
        ),
      ),
    ),
  ),
);

/// A server that has one delivery, refused for [reason].
class _RefusedDelivery implements LinkedInvoiceRepository {
  const _RefusedDelivery(this.reason);

  final String reason;

  @override
  Future<Map<String, LinkedInvoiceDelivery>?> deliveriesOf(String workspaceId) async => {
    'invoice': LinkedInvoiceDelivery(
      DateTime.utc(2026, 12),
      business: 'Atelier Plume',
      became: LinkedBecame.refused,
      refusedOn: DateTime(2026, 12, 3),
      refusedReason: reason,
    ),
  };

  @override
  Future<LinkedAnswer> deliver(String invoiceId, String requestId, {String? businessId, bool ofSeveral = false}) =>
      throw UnimplementedError();
}

void main() {
  final l10n = AppLocalizationsEn();

  testWidgets('a refused invoice says the day and the reason as plain text', (tester) async {
    await _show(tester, LinkedBecame.refused, reason: '<b>Wrong price</b>');
    expect(find.textContaining('Refused · '), findsOneWidget);
    expect(find.text('<b>Wrong price</b>'), findsOneWidget);
  });

  testWidgets('each word has its sentence, and none of them says paid', (tester) async {
    for (final became in LinkedBecame.values) {
      await _show(tester, became);
      final said = [for (final t in tester.widgetList<Text>(find.byType(Text))) t.data ?? ''];
      expect(said, hasLength(2));
      expect(said.join(' ').toLowerCase(), isNot(contains('paid')));
    }
  });

  testWidgets('a server of before says nothing more', (tester) async {
    await _show(tester, null);
    expect(find.byType(Text), findsNothing);
  });

  for (final filming in [true, false]) {
    testWidgets('the reason of a refusal ${filming ? 'is a reference while the app is filmed' : 'is read as it was typed'}', (
      tester,
    ) async {
      const reason = 'Ask Marie Dupont, 06 12 34 56 78';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordingPrivacyProvider.overrideWithValue(filming),
            linkedInvoiceRepositoryProvider.overrideWithValue(const _RefusedDelivery(reason)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (_, ref, _) => switch (ref.watch(linkedInvoiceDeliveriesProvider('business')).value?['invoice']) {
                  final delivery? => LinkedBecameNote(delivery: delivery, business: 'Atelier Plume'),
                  null => const SizedBox.shrink(),
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Refused · '), findsOneWidget);
      expect(find.text(reason), filming ? findsNothing : findsOneWidget);
      expect(find.text(recordingReference(reason)), filming ? findsOneWidget : findsNothing);
    });
  }

  test('the inbox names what differs from the first invoice', () {
    String? said(Set<String> differs) =>
        sameNumberText(l10n, (issueDate: '2026-12-03', dueDate: '2027-01-03', differs: differs), '2027-02-03', (d) => d);
    expect(said({'due_date'}), 'Same number as the invoice of 2026-12-03, but due on 2027-02-03 instead of 2027-01-03');
    expect(said({'lines', 'pay_to'}), 'Same number as the invoice of 2026-12-03, but with other lines, with other bank details');
    expect(said({'a word of a newer server'}), isNull);
  });
}
