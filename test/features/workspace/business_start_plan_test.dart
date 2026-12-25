// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the answers about a new business come to: the same functions as on the page of levels, the place in VAT with the
// country's usual rate, and who said each answer.
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/business_start_plan.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate, VatRegime;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/setup_answer_plans.dart';

const _rates = [VatRate(label: '20 %', percent: 20, isDefault: true), VatRate(label: '10 %', percent: 10)];

final _kinds = [
  for (final (i, e) in businessKindProfiles.entries.indexed)
    BusinessKind(code: e.key, sortOrder: i, profile: e.value, profileVersion: 3, profileDigest: 'digest-${e.key}'),
];

/// What [draft] comes to in France.
BusinessStartPlan _plan(BusinessStartDraft draft) =>
    planBusinessStart(draft, place: (country: 'FR', hasVat: true), kinds: _kinds, rates: _rates);

void main() {
  test('the usual answers of each kind bring what the page of levels brings', () {
    for (final kind in KnownBusinessKind.values) {
      final stored = newBusinessOf(kind);
      expect(
        resolveEnabledFeatures(_plan(BusinessStartDraft(kind: kind)).start.flags),
        featuresAfter(stored, usualPlanOf(stored, kind).change),
        reason: kind.code,
      );
    }
  });

  test('registered for VAT brings the usual rates, not registered brings none', () {
    const freelancer = BusinessStartDraft(kind: KnownBusinessKind.freelancer);
    final yes = _plan(freelancer.withAnswer('vat_registered', yes: true));
    expect(yes.start.tax!.regime, VatRegime.vatRegistered);
    expect(yes.start.tax!.rates.singleWhere((r) => r.isDefault).percent, 20);
    expect(yes.comesOn, contains(WorkspaceFeature.vatDeclarations));
    final no = _plan(freelancer);
    expect(no.start.tax!.rates, isEmpty);
    expect(no.comesOn, isNot(contains(WorkspaceFeature.vatDeclarations)));
  });

  test('without VAT a business starts as a small one, and an association as outside VAT', () {
    // Each invoice prints the sentence of this reason: a small business that said it is outside VAT would state a falsehood.
    for (final kind in KnownBusinessKind.values) {
      final plan = _plan(BusinessStartDraft(kind: kind).withAnswer('vat_registered', yes: false));
      expect(
        plan.start.tax!.regime,
        kind == KnownBusinessKind.association ? VatRegime.notSubject : VatRegime.exempt,
        reason: kind.code,
      );
    }
  });

  test('a country without VAT leaves the place in VAT unsaid', () {
    final plan = planBusinessStart(
      const BusinessStartDraft(kind: KnownBusinessKind.studio),
      place: (country: 'US', hasVat: false),
      kinds: _kinds,
      rates: const [],
    );
    expect(plan.start.tax, isNull);
    expect(plan.start.setup!.answers['vat_registered'], isFalse);
  });

  test('an answer given by hand is the owner\'s, every other one the kind\'s', () {
    final start = _plan(
      const BusinessStartDraft(kind: KnownBusinessKind.studio).withAnswer('books_places', yes: true),
    ).start;
    expect(start.setup!.provenance.answerSource('books_places'), SetupAnswerSource.owner);
    expect(start.setup!.provenance.answerSource('vat_registered'), SetupAnswerSource.kind);
    expect(start.setup!.provenance.answerSource('pay_online'), SetupAnswerSource.kind);
    expect((start.kind.version, start.kind.digest), (3, 'digest-studio'));
    expect(start.shopType, isNull);
  });

  test('what was answered stands first in the lists', () {
    final freelancer = _plan(const BusinessStartDraft(kind: KnownBusinessKind.freelancer));
    expect(freelancer.comesOn.take(3), [
      WorkspaceFeature.invoicing,
      WorkspaceFeature.customerQuotes,
      WorkspaceFeature.serviceFulfilment,
    ]);
    expect(freelancer.staysOff, contains(WorkspaceFeature.placeBooking));
    expect(
      _plan(const BusinessStartDraft(kind: KnownBusinessKind.coworking)).comesOn.first,
      WorkspaceFeature.placeBooking,
    );
  });

  test('the functions that come from an answer are told from the ones the kind brings along', () {
    final shop = _plan(const BusinessStartDraft(kind: KnownBusinessKind.shop).withAnswer('makes_quotes', yes: true));
    expect(shop.comesOn.takeWhile(shop.answered.contains), [
      WorkspaceFeature.invoicing,
      WorkspaceFeature.counterReceipts,
      WorkspaceFeature.customerQuotes,
      WorkspaceFeature.stockManagement,
    ]);
    expect(shop.staysOff.takeWhile(shop.answered.contains), [WorkspaceFeature.salesOrders]);
    expect(shop.answered, hasLength(5));
  });
}
