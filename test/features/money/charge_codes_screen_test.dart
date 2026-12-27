// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the kinds of delivery charge: who may change them, what a save sends, and where a refusal stands.
import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/charge_code.dart';
import 'package:deskilo/features/money/presentation/screens/charge_codes_screen.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/member_display_providers.dart' show mayChangeSettingsProvider;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// Opens the page over [codes], for somebody who may change the settings or not.
Future<void> _pump(WidgetTester tester, InMemoryChargeCodes codes, {bool mayChange = true, Size size = const Size(1280, 1400)}) async {
  await pumpApp(
    tester,
    const ChargeCodesScreen(),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      chargeCodeRepositoryProvider.overrideWithValue(codes),
      mayChangeSettingsProvider.overrideWithValue(mayChange),
      vatRatesProvider.overrideWith(
        (ref) async => const [
          VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true),
          VatRate(id: 'r-55', label: 'Reduced', percent: 5.5),
        ],
      ),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key)).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await tester.pump();
}

void main() {
  testWidgets('a new charge with a rate of its own that comes by itself is saved with every field', (tester) async {
    final codes = InMemoryChargeCodes.starter();
    await _pump(tester, codes);
    await _tap(tester, 'charge-code-add');
    expect(find.byKey(const ValueKey('charge-code-rate')), findsNothing, reason: 'the rate is chosen only with one of its own');
    expect(find.byKey(const ValueKey('charge-code-free-from')), findsNothing);
    await _type(tester, 'charge-code-code', 'HANDLING');
    await _type(tester, 'charge-code-label', 'Handling');
    await _tap(tester, 'charge-code-vat');
    await _tap(tester, 'charge-code-vat-own');
    await _tap(tester, 'charge-code-auto');
    // nothing is sent while a field is missing, and each says so
    await _tap(tester, 'charge-code-save');
    expect(find.text(_en.chargeCodeRateMissing), findsOneWidget);
    expect(find.text(_en.chargeCodeAmountInvalid), findsOneWidget);
    expect(codes.codes, hasLength(2));

    await _tap(tester, 'charge-code-rate');
    await _tap(tester, 'charge-code-rate-r-55');
    await _type(tester, 'charge-code-amount', '7.50');
    await _type(tester, 'charge-code-free-from', '200');
    await _tap(tester, 'charge-code-save');
    final saved = codes.codes.singleWhere((c) => c.code == 'HANDLING');
    expect((saved.label, saved.vatRateId, saved.auto, saved.amountMinor, saved.freeFromMinor, saved.active),
        ('Handling', 'r-55', true, 750, 20000, true));
    expect(find.byKey(const ValueKey('charge-code-open-HANDLING')), findsOneWidget);
  });

  testWidgets('one with a rate of its own belongs to the goods until it is made a service of its own', (tester) async {
    final codes = InMemoryChargeCodes.starter();
    await _pump(tester, codes);
    ChargeCode packing() => codes.codes.singleWhere((c) => c.code == 'PACKING');
    await _tap(tester, 'charge-code-open-PACKING');
    expect(find.byKey(const ValueKey('charge-code-with')), findsNothing, reason: 'one that follows the goods has no choice');
    await _tap(tester, 'charge-code-vat');
    await _tap(tester, 'charge-code-vat-own');
    await _tap(tester, 'charge-code-rate');
    await _tap(tester, 'charge-code-rate-r-55');
    expect(find.text(_en.chargeCodeWithGoods), findsOneWidget);
    expect(find.text(_en.chargeCodeWithHint), findsOneWidget);
    await _tap(tester, 'charge-code-with');
    await _tap(tester, 'charge-code-with-service');
    await _tap(tester, 'charge-code-save');
    expect((packing().goesWith, packing().toWire()['vat_with']), (ChargeGoesWith.service, 'service'));

    // back to the rates of the goods: the choice is gone, also when a rate of its own comes back
    await _tap(tester, 'charge-code-open-PACKING');
    expect(find.text(_en.chargeCodeWithService), findsOneWidget);
    await _tap(tester, 'charge-code-vat');
    await _tap(tester, 'charge-code-vat-follow');
    await _tap(tester, 'charge-code-vat');
    await _tap(tester, 'charge-code-vat-own');
    expect(find.text(_en.chargeCodeWithGoods), findsOneWidget);
    await _tap(tester, 'charge-code-vat');
    await _tap(tester, 'charge-code-vat-follow');
    await _tap(tester, 'charge-code-save');
    expect((packing().goesWith, packing().toWire().containsKey('vat_with')), (ChargeGoesWith.goods, false));
  });

  testWidgets('a choice the server refuses is said at its field', (tester) async {
    final codes = InMemoryChargeCodes.starter();
    await _pump(tester, codes);
    await _tap(tester, 'charge-code-open-PACKING');
    await _tap(tester, 'charge-code-vat');
    await _tap(tester, 'charge-code-vat-own');
    await _tap(tester, 'charge-code-rate');
    await _tap(tester, 'charge-code-rate-r-55');
    codes.failNext = const PostgrestException(message: 'refused', code: DkCode.dkq06, details: 'vat_with');
    await _tap(tester, 'charge-code-save');
    expect(find.descendant(of: find.byKey(const ValueKey('charge-code-with')), matching: find.text(_en.chargeCodeWithInvalid)), findsOneWidget);
    expect(codes.codes.singleWhere((c) => c.code == 'PACKING').vatRateId, isNull);
  });

  testWidgets('one is switched off at the revision it was read, and its code stays', (tester) async {
    final codes = InMemoryChargeCodes.starter();
    await _pump(tester, codes);
    await _tap(tester, 'charge-code-open-PACKING');
    expect(tester.widget<TextField>(find.descendant(of: find.byKey(const ValueKey('charge-code-code')), matching: find.byType(TextField))).enabled, isFalse);
    await _tap(tester, 'charge-code-active');
    await _tap(tester, 'charge-code-save');
    final saved = codes.codes.singleWhere((c) => c.code == 'PACKING');
    expect((saved.active, saved.revision, saved.amountMinor), (false, 2, 500));
    expect(find.text(_en.chargeCodeOff), findsOneWidget);
  });

  testWidgets('a taken code is refused at its field; one changed meanwhile is said, and nothing is written', (tester) async {
    final codes = InMemoryChargeCodes.starter();
    await _pump(tester, codes);
    await _tap(tester, 'charge-code-add');
    await _type(tester, 'charge-code-code', 'packing');
    await _type(tester, 'charge-code-label', 'Boxes');
    await _tap(tester, 'charge-code-save');
    final field = find.byKey(const ValueKey('charge-code-code'));
    expect(find.descendant(of: field, matching: find.text(_en.chargeCodeCodeTaken)), findsOneWidget);
    await _type(tester, 'charge-code-code', 'BOXES');
    await _tap(tester, 'charge-code-save');
    expect(codes.codes.map((c) => c.code), contains('BOXES'));

    await _tap(tester, 'charge-code-open-PACKING');
    final packing = codes.codes.singleWhere((c) => c.code == 'PACKING');
    await codes.save('ws-1', packing, requestId: 'somebody else');
    await _type(tester, 'charge-code-label', 'Mine');
    await _tap(tester, 'charge-code-save');
    expect(find.text(_en.chargeCodeStale), findsOneWidget);
    expect(codes.codes.singleWhere((c) => c.code == 'PACKING').label, 'Packing');
  });

  testWidgets('whoever may not change the settings reads the list and gets no editor', (tester) async {
    await _pump(tester, InMemoryChargeCodes.starter(), mayChange: false, size: const Size(390, 844));
    expect(find.byKey(const ValueKey('charge-code-add')), findsNothing);
    await _tap(tester, 'charge-code-open-PACKING');
    expect(find.byKey(const ValueKey('charge-code-save')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('its card is on the page of master data with the function on, for whoever may read the list', () {
    bool on(WorkspaceFeature f) => true;
    bool off(WorkspaceFeature f) => f != WorkspaceFeature.deliveryCharges;
    expect(masterDataKindsFor(on, {WorkspacePermission.issueInvoices}), contains(MasterDataKind.deliveryCharges));
    expect(masterDataKindsFor(off, {WorkspacePermission.issueInvoices}), isNot(contains(MasterDataKind.deliveryCharges)));
    expect(masterDataKindsFor(on, const {}), isNot(contains(MasterDataKind.deliveryCharges)));
  });
}
