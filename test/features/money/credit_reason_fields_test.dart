// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reasons offered for a credit note fit what the invoice sold: those of goods for goods, those of services for
// services, both for an invoice of the two.
import 'package:deskilo/features/money/application/credit_note_choices.dart';
import 'package:deskilo/features/money/domain/credit_note_check.dart';
import 'package:deskilo/features/money/presentation/invoicing/credit_note_choice_fields.dart';
import 'package:deskilo/features/money/presentation/invoicing/credit_note_words.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// The codes the open list offers, in their order, for an invoice that sells [goods], [services] or both; [held] is the
/// reason chosen before.
Future<List<String>> _offered(WidgetTester tester, {required bool goods, required bool services, CreditNoteReason? held}) async {
  final note = TextEditingController();
  addTearDown(note.dispose);
  await pumpApp(
    tester,
    Scaffold(
      body: CreditReasonFields(
        choices: CreditNoteChoices()..reason = held,
        note: note,
        onChanged: () {},
        goods: goods,
        services: services,
      ),
    ),
    size: const Size(900, 900),
  );
  await tester.tap(find.byKey(const ValueKey('invoice-credit-reason')));
  await tester.pumpAndSettle();
  return [
    for (final code in [for (final r in CreditNoteReason.values) r.wire, 'other'])
      if (tester.any(find.byKey(ValueKey('invoice-credit-reason-$code')))) code,
  ];
}

void main() {
  const ofGoods = ['damaged', 'wrong_item'];
  const ofServices = ['service_not_provided', 'service_not_as_agreed'];
  const ofAny = ['price_agreed_later', 'other'];

  testWidgets('services are credited for reasons of services', (tester) async {
    expect(await _offered(tester, goods: false, services: true), unorderedEquals([...ofServices, ...ofAny]));
  });

  testWidgets('goods are credited for reasons of goods', (tester) async {
    expect(await _offered(tester, goods: true, services: false), unorderedEquals([...ofGoods, ...ofAny]));
  });

  testWidgets('an invoice of both offers both', (tester) async {
    expect(await _offered(tester, goods: true, services: true), unorderedEquals([...ofGoods, ...ofServices, ...ofAny]));
  });

  testWidgets('a reason chosen before stays in the list', (tester) async {
    expect(await _offered(tester, goods: false, services: true, held: CreditNoteReason.damaged), contains('damaged'));
  });

  test('a credit note says its reason in words, in the language of the reader', () {
    expect(creditNoteReasonText(AppLocalizationsFr(), 'service_not_provided'), 'Prestation non réalisée');
    expect(creditNoteReasonText(AppLocalizationsFr(), 'damaged'), 'Endommagé');
  });
}
