// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The notice of a quote or an order about goods that cross a border: what it says, which button it offers to whom, and that
// a refused answer keeps what was typed.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/goods_abroad.dart';
import 'package:deskilo/features/money/domain/standalone_missing.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/presentation/widgets/goods_abroad_notice.dart';
import 'package:deskilo/features/money/presentation/widgets/goods_abroad_sheets.dart';
import 'package:deskilo/features/money/providers/goods_abroad_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _document = (workspaceId: 'w', subjectId: 's', isOrder: true, id: 'o');

/// Keeps what was sent; fails once with [refusal].
class _Repository implements GoodsAbroadRepository {
  AppFailure? refusal;
  final sent = <String>[];

  void _take(String words) {
    if (refusal case final error?) {
      refusal = null;
      throw error;
    }
    sent.add(words);
  }

  @override
  Future<GoodsAbroadFacts?> facts(String workspaceId, String subjectId) async => null;

  @override
  Future<List<GoodsHomeVatSaid>> saidOnInvoice(String workspaceId, String invoiceId) async => const [];

  @override
  Future<void> sayHomeVat(
    GoodsDocument document, {
    required String from,
    required String to,
    required GoodsSender? sender,
    required String reason,
  }) async => _take('$from $to ${sender?.wire} $reason');

  @override
  Future<void> giveCountry(GoodsDocument document, String country, {String? addressId}) async =>
      _take('$country $addressId');
}

/// The server's answer for one line that goes from France to Germany with the answer [answer].
GoodsAbroad _answer(String answer, {
  String by = 'business',
  bool may = true,
  List<Object?> said = const [],
  Map<String, Object?>? term,
}) =>
    GoodsAbroad.of({
      'country_by': by,
      'country_may': may,
      'address_may': may,
      'lines': [
        {'from': 'FR', 'to': 'DE', 'address_id': 'a1', 'answer': answer},
      ],
      'said': said,
      'term': ?term,
    })!;

Future<_Repository> _pump(WidgetTester tester, GoodsAbroad answer) async {
  final repository = _Repository();
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(child: GoodsAbroadNotice(document: _document, answer: answer)),
    ),
    overrides: [...standardTestOverrides(), goodsAbroadRepositoryProvider.overrideWithValue(repository)],
  );
  await tester.pumpAndSettle();
  return repository;
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps [target] and waits until the sheet it opens or closes stands still.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the home VAT is confirmed with a sender and a reason; a refusal keeps what was typed', (tester) async {
    final repository = await _pump(tester, _answer('home_vat'));
    await _tap(tester, _key('goods-abroad-home-vat-FR-DE'));
    expect(_key('goods-abroad-confirming'), findsOneWidget);
    await tester.enterText(
      find.descendant(of: _key('goods-abroad-reason'), matching: find.byType(EditableText)),
      'The tax office said so',
    );
    repository.refusal = const Refusal(code: DkCode.dkq24, details: 'sender');
    await _tap(tester, _key('goods-abroad-home-vat-submit'));
    expect(find.text('Choose who sends the goods.'), findsOneWidget);
    expect(find.text('The tax office said so'), findsOneWidget);
    await _tap(tester, _key('goods-abroad-sender'));
    await _tap(tester, find.text('A carrier we ordered').last);
    await _tap(tester, _key('goods-abroad-home-vat-submit'));
    expect(repository.sent, ['FR DE carrier_business The tax office said so']);
    expect(_key('goods-abroad-confirming'), findsNothing);
  });

  testWidgets('the sender the delivery term names is proposed, and the record keeps the one the person chose', (tester) async {
    final repository = await _pump(tester, _answer('home_vat', term: {'code': 'EXW', 'place': 'Hamburg'}));
    await _tap(tester, _key('goods-abroad-home-vat-FR-DE'));
    expect(find.text(_en.goodsAbroadSenderCustomer), findsOneWidget);
    expect(find.text(_en.goodsAbroadSenderFromTerm('EXW Hamburg')), findsOneWidget);
    expect(repository.sent, isEmpty, reason: 'opening the sheet confirms nothing');
    await _tap(tester, _key('goods-abroad-sender'));
    await _tap(tester, find.text(_en.goodsAbroadSenderBusiness).last);
    expect(find.text(_en.goodsAbroadSenderFromTerm('EXW Hamburg')), findsNothing, reason: 'this one the person chose');
    await tester.enterText(
      find.descendant(of: _key('goods-abroad-reason'), matching: find.byType(EditableText)),
      'We drove them there',
    );
    await _tap(tester, _key('goods-abroad-home-vat-submit'));
    expect(repository.sent, ['FR DE business We drove them there']);
  });

  testWidgets('a term that leaves two senders open proposes none and says what it means', (tester) async {
    final repository = await _pump(tester, _answer('home_vat', term: {'code': 'DAP', 'place': 'Lyon'}));
    await _tap(tester, _key('goods-abroad-home-vat-FR-DE'));
    expect(find.text(_en.goodsAbroadSenderTermOpen('DAP Lyon')), findsOneWidget);
    for (final sender in GoodsSender.values) {
      expect(find.text(goodsSenderLabel(_en, sender)), findsNothing);
    }
    await _tap(tester, _key('goods-abroad-home-vat-submit'));
    expect(repository.sent, ['FR DE null '], reason: 'who sends them is never sent without a choice');
  });

  testWidgets('without a term, or with one this app does not know, the sheet asks as before', (tester) async {
    for (final term in [null, {'code': 'NEW', 'place': 'Lyon'}]) {
      await _pump(tester, _answer('home_vat', term: term));
      await _tap(tester, _key('goods-abroad-home-vat-FR-DE'));
      expect(find.textContaining('delivery term'), findsNothing);
      expect(find.text(_en.goodsAbroadSenderCustomer), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a person with an own profile adds the country, so there is no button', (tester) async {
    await _pump(tester, _answer('customer_country', by: 'person', may: false));
    expect(_key('goods-abroad-person-adds'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('who may not change customers reads who can add the country', (tester) async {
    await _pump(tester, _answer('customer_country', may: false));
    expect(_key('goods-abroad-manager-adds'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('a missing country has its button, for the customer and for a saved address', (tester) async {
    await _pump(tester, _answer('customer_country'));
    expect(_key('goods-abroad-customer-country'), findsOneWidget);
    await _pump(tester, _answer('delivery_country'));
    expect(_key('goods-abroad-address-country-a1'), findsOneWidget);
  });

  testWidgets('a customer abroad is said and offers nothing', (tester) async {
    await _pump(tester, _answer('customer_abroad'));
    expect(find.text('These goods cannot be invoiced yet'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('what was said stands with name, sender and reason, on a narrow screen with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(
      tester,
      _answer('ok', said: [
        {'from': 'FR', 'to': 'DE', 'sender': 'customer', 'reason': 'Own lorry', 'on': '2026-12-01', 'by': 'Ada Roth'},
      ]),
    );
    expect(find.textContaining('Ada Roth'), findsOneWidget);
    expect(find.textContaining('Own lorry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a connection that breaks keeps the country and the reason, and the next try goes through', (tester) async {
    final repository = await _pump(tester, _answer('ok'));
    final page = tester.element(find.byType(GoodsAbroadNotice));
    final country = showGoodsCountrySheet(page, _document, addressId: 'a1');
    await tester.pumpAndSettle();
    final label = await pickInCountryLookup(tester, const ValueKey('goods-abroad-country'), 'Italy', 'IT');
    repository.refusal = const TransportFailure('offline');
    await _tap(tester, _key('goods-abroad-country-submit'));
    expect(countryLookupShown(tester, const ValueKey('goods-abroad-country')), label);
    await _tap(tester, _key('goods-abroad-country-submit'));
    expect(await country, isTrue);
    expect(repository.sent, ['IT a1']);

    final said = showGoodsHomeVatSheet(page, _document, from: 'FR', to: 'DE');
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: _key('goods-abroad-reason'), matching: find.byType(EditableText)), 'Fair');
    repository.refusal = const TransportFailure('offline');
    await _tap(tester, _key('goods-abroad-home-vat-submit'));
    expect(find.text('Fair'), findsOneWidget);
    await _tap(tester, _key('goods-abroad-home-vat-submit'));
    expect(await said, isTrue);
    expect(repository.sent.last, 'FR DE null Fair');
  });

  for (final locale in AppLocalizations.supportedLocales) {
    test('no raw name reaches a page in ${locale.languageCode}', () {
      final l10n = lookupAppLocalizations(locale);
      final facts = [
        StandaloneDraftFact.goodsCustomerCountry.wire,
        for (final fact in ['goods_cross_border', 'goods_delivery_country', 'goods_home_vat']) 'line_2_$fact',
      ];
      expect(salesDocumentMissingList(l10n, facts), isNot(contains('_')));
      expect(standaloneMissingList(l10n, facts), isNot(contains('_')));
      final other = goodsAbroadProblemText(l10n, null, null);
      for (final detail in ['sender', 'reason', 'way', 'country', 'append_only', 'own_profile']) {
        expect(goodsAbroadProblemText(l10n, DkCode.dkq24, detail), isNot(anyOf(other, contains('_'))));
      }
    });
  }
}
