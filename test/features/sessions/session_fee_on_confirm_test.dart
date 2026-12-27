// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice per supplier on the sheet of a fee: a confirmed statement writes the bill or waits for the invoice. Waiting is
// proposed to a supplier with a VAT number, and nothing is kept before the person saves.
import 'dart:async';

import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/presentation/session_fee_rule_sheet.dart';
import 'package:deskilo/features/sessions/providers/session_fee_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _supplier = 'sup-emil';

/// The fees of one teacher, whose supplier has a VAT number when [vat], in a business that writes the bill when [writes].
/// Three classes were given in September; [refuses] makes the read of the supplier fail.
class _Fees extends InMemorySessionFees {
  _Fees({required bool vat, bool writes = true, this.refuses = false})
    : super(
        FeeBooks(
          currency: 'EUR',
          today: () => DateTime(2026, 10, 15),
          sessions: () => [
            GivenSession(
              id: 'a',
              practitionerId: 'p-emil',
              engagementId: 'e-emil',
              serviceId: 's-mat',
              startsAt: DateTime(2026, 9, 3, 18),
              minutes: 60,
              booked: 4,
              attended: 4,
            ),
          ],
          engagements: () => [
            PractitionerEngagement(
              id: 'e-emil',
              practitionerId: 'p-emil',
              kind: EngagementKind.contractor,
              validFrom: DateTime(2025),
              supplierId: _supplier,
              supplierName: 'Emil Brandt Pilates',
            ),
          ],
          suppliers: () => const [FeeSupplier(id: _supplier, name: 'Emil Brandt Pilates')],
          practitionerNames: const {'p-emil': 'Emil Brandt'},
          serviceNames: const {'s-mat': 'Mat Pilates'},
          bills: InMemoryFeeBills(),
          generates: () => writes,
          hasVatNumber: (id) => vat && id == _supplier,
        ),
      );

  bool refuses;

  @override
  Future<SupplierFeeTerms> supplierTerms(String workspaceId, String supplierId) =>
      refuses ? Future.error(StateError('no line')) : super.supplierTerms(workspaceId, supplierId);

  Future<FeeOnConfirm?> get saved async => (await super.supplierTerms('ws-1', _supplier)).saved;
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The sheet of a new fee, or of [rule], over the fees of [fees]; the business writes the bill when [writes].
Future<void> _open(WidgetTester tester, _Fees fees, {SessionFeeRule? rule}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext page;
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        sessionFeePortProvider.overrideWithValue(fees),
        feeMakesBillProvider.overrideWith((ref, _) async => fees.books.generates()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              page = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    ),
  );
  unawaited(
    showSessionFeeRuleSheet(
      page,
      FeeRuleTarget(
        workspaceId: 'ws-1',
        supplierId: _supplier,
        engagementId: 'e-emil',
        practitionerId: 'p-emil',
        currency: 'EUR',
        from: DateTime(2026, 9),
        services: const [('s-mat', 'Mat Pilates')],
      ),
      rule: rule,
    ),
  );
  await tester.pumpAndSettle();
}

/// The choice shown as made; null when none is.
String? _chosen(WidgetTester tester) {
  for (final c in FeeOnConfirm.values) {
    final chip = find.descendant(of: _key('fee-on-confirm-${c.wire}'), matching: find.byType(ChoiceChip), matchRoot: true);
    if (tester.widget<ChoiceChip>(chip).selected) return c.wire;
  }
  return null;
}

Future<void> _save(WidgetTester tester) async {
  await tester.enterText(find.descendant(of: _key('fee-rule-amount'), matching: find.byType(EditableText)), '40');
  await tester.ensureVisible(_key('fee-rule-save'));
  await tester.tap(_key('fee-rule-save'));
  await tester.pumpAndSettle();
}

void main() {
  final en = AppLocalizationsEn();
  setUpAll(initializeDateFormatting);

  testWidgets('a supplier with a VAT number: waiting is proposed with the reason, and kept once the fee is saved', (tester) async {
    final fees = _Fees(vat: true);
    await _open(tester, fees);
    expect(_chosen(tester), 'await');
    expect(find.text(en.sessionFeeOnConfirmVat), findsOneWidget);
    expect(find.text(en.sessionFeeOnConfirmScope), findsOneWidget);
    expect(await fees.saved, isNull, reason: 'a proposal is not saved');
    await _save(tester);
    expect(await fees.saved, FeeOnConfirm.awaitInvoice);
  });

  testWidgets('leaving the sheet keeps nothing', (tester) async {
    final fees = _Fees(vat: true);
    await _open(tester, fees);
    await tester.tap(_key('fee-on-confirm-generate'));
    await tester.pumpAndSettle();
    await tester.tap(_key('form-sheet-cancel'));
    await tester.pumpAndSettle();
    expect(await fees.saved, isNull);
  });

  testWidgets('without a VAT number the setting of the business is shown, and goes on to hold', (tester) async {
    for (final writes in [true, false]) {
      final fees = _Fees(vat: false, writes: writes);
      await _open(tester, fees);
      expect(_chosen(tester), writes ? 'generate' : 'await');
      expect(find.text(en.sessionFeeOnConfirmVat), findsNothing);
      await _save(tester);
      expect(await fees.saved, isNull, reason: 'nobody chose for this supplier');
    }
  });

  testWidgets('the choice made goes before the proposal, is shown the next time, and a statement follows it', (tester) async {
    final fees = _Fees(vat: true, writes: false);
    await _open(tester, fees);
    await tester.tap(_key('fee-on-confirm-generate'));
    await tester.pumpAndSettle();
    expect(find.text(en.sessionFeeOnConfirmVat), findsNothing);
    await _save(tester);
    expect(await fees.saved, FeeOnConfirm.writeBill);
    final rule = (await fees.rules('ws-1')).single;
    await _open(tester, fees, rule: rule);
    expect(_chosen(tester), 'generate');
    expect(find.text(en.sessionFeeOnConfirmVat), findsNothing);
    final s = (await fees.propose('ws-1', supplierId: _supplier, day: DateTime(2026, 9), requestId: 'r')).statement;
    expect(s.makesBill, isTrue, reason: 'the business waits, this supplier does not');
    final done = await fees.confirm('ws-1', statementId: s.id, revision: s.revision, requestId: 'c');
    expect(done.statement.document?.state, 'pending');

    // the fee paid now: its sheet ends it, and the choice is still there to change
    await _open(tester, fees, rule: (await fees.rules('ws-1')).single);
    expect(_key('fee-rule-used'), findsOneWidget);
    await tester.tap(_key('fee-on-confirm-await'));
    await tester.pumpAndSettle();
    await tester.tap(_key('fee-rule-save'));
    await tester.pumpAndSettle();
    expect(await fees.saved, FeeOnConfirm.awaitInvoice);
  });

  testWidgets('a paid fee shows what holds now, and proposes nothing', (tester) async {
    final fees = _Fees(vat: true);
    await fees.saveRule(
      'ws-1',
      SessionFeeRuleDraft(engagementId: 'e-emil', basis: FeeBasis.session, amountMinor: 4000, validFrom: DateTime(2026, 9)),
      requestId: 'rule',
    );
    final s = (await fees.propose('ws-1', supplierId: _supplier, day: DateTime(2026, 9), requestId: 'r')).statement;
    await fees.confirm('ws-1', statementId: s.id, revision: s.revision, requestId: 'c');
    await _open(tester, fees, rule: (await fees.rules('ws-1')).single);
    expect(_chosen(tester), 'generate');
    expect(find.text(en.sessionFeeOnConfirmVat), findsNothing);
  });

  testWidgets('a supplier that could not be read: the fee is saved, the choice is left alone', (tester) async {
    final fees = _Fees(vat: true, refuses: true);
    await _open(tester, fees);
    expect(_key('fee-on-confirm-retry'), findsOneWidget);
    expect(_key('fee-on-confirm-await'), findsNothing);
    fees.refuses = false;
    await tester.tap(_key('fee-on-confirm-retry'));
    await tester.pumpAndSettle();
    expect(_chosen(tester), 'await');
  });

  test('the statement says what holds for its supplier', () {
    SessionFeeStatement read(String? word) => SessionFeeStatement.fromJson({
      'id': 'st',
      'supplier_id': _supplier,
      'period_start': '2026-09-01',
      'period_end': '2026-10-01',
      'currency': 'EUR',
      'state': 'proposed',
      'revision': 1,
      'lines': const <Object>[],
      'to_settle': const <Object>[],
      'total_minor': 0,
      'on_confirm': word,
    });
    expect((read('generate').makesBill, read('await').makesBill), (true, false));
  });
}
