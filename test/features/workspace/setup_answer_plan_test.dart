// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The questions of the setup and what their answers change.
//   * The table is whole: a question stands after the ones it depends on and names additions that exist.
//   * Opening changes nothing; a yes brings the feature that stands for it and a no takes it out, also where a business
//     has only half of the level on.
//   * Who sees which question: the kinds it is asked of, a feature that is on, an answer already given.
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_answer_plan.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_opening.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/setup_answer_plans.dart';

/// The ids of the questions a business of [kinds] sees.
Set<String> _shown(
  Set<KnownBusinessKind>? kinds, {
  Set<String> yes = const {},
  Set<WorkspaceFeature> stored = const {},
  String? country = 'FR',
}) => {
  for (final q in shownSetupQuestions(
    answers: SetupAnswers(yes),
    opening: SetupAnswers(yes),
    stored: stored,
    kinds: kinds,
    country: country,
  ))
    q.id,
};

void main() {
  test('the table is whole', () {
    final before = <String>{};
    for (final q in setupQuestionTable) {
      expect(before, containsAll(q.onlyAfter), reason: '${q.id} stands after what it depends on');
      expect(before.add(q.id), isTrue, reason: '${q.id} stands once');
      expect(q.askedOf, isNotEmpty, reason: q.id);
      expect(q.askedOf, containsAll(q.usualYes), reason: q.id);
      for (final id in q.brings) {
        expect(setupAdditionOf(id), isNotNull, reason: '${q.id}: $id');
      }
    }
    expect(setupQuestions, hasLength(22));
  });

  test('opening changes nothing for a new business of any kind, although half of its levels are on', () {
    for (final kind in KnownBusinessKind.values) {
      final plan = planOfKind(newBusinessOf(kind), kind);
      expect(plan.change.isEmpty, isTrue, reason: kind.name);
      expect(plan.requested, isEmpty, reason: kind.name);
    }
  });

  test('a yes brings the feature that stands for it, and a no takes it out again', () {
    for (final q in setupQuestionTable) {
      final feature = q.standsFor;
      if (feature == null) continue;
      final kind = q.askedOf.first;
      final yes = planOfKind(const {}, kind, answers: SetupAnswers({q.id, ...q.onlyAfter.take(1)})).change;
      expect(yes.switchOn, contains(feature), reason: q.id);
      // registered for VAT and owed money by members are usual answers that keep invoices of their own: no to them too
      final no = planOfKind(featuresAfter(const {}, yes), kind, no: {q.id, 'vat_registered', 'members_owe_money'}).change;
      expect(no.switchOff, contains(feature), reason: q.id);
    }
  });

  test('a no counts for a business that has half of the level on, and switches nothing on', () {
    const freelancer = KnownBusinessKind.freelancer;
    final stored = newBusinessOf(freelancer);
    expect(currentSetupLevels(stored, country: 'FR')[SetupProcess.purchases], isNot('full'));
    final change = planOfKind(stored, freelancer, no: {'tracks_purchases'}).change;
    expect(change.switchOff, contains(WorkspaceFeature.purchases));
    expect(change.switchOn, isEmpty);
  });

  test('members who owe money get their invoices only where invoices are issued', () {
    Map<String, bool> additions(Set<String> yes) =>
        planOfKind(const {}, KnownBusinessKind.coworking, answers: SetupAnswers(yes)).change.additions;
    expect(additions({'members_owe_money'}), isEmpty);
    expect(additions({'members_owe_money', 'issue_invoices'}), {'member_invoices': true});
  });

  test('the additions that fit the answers are suggested and wait for the owner', () {
    Set<String> suggested(Set<String> yes) =>
        planOfKind(const {}, KnownBusinessKind.studio, answers: SetupAnswers(yes)).suggested;
    expect(suggested({'issue_invoices'}), {'payment_reminders', 'report_design'});
    expect(suggested({'issue_invoices', 'books_places'}), {
      'payment_reminders',
      'report_design',
      'carnets',
      'guest_passes',
    });
    expect(suggested({'gives_sessions'}), {'sessions', 'teachers'});
    expect(suggested({'tracks_purchases'}), {'payment_reminders', 'report_design', 'premises'});
  });

  test('a studio without classes and places has no approval and no tablet, and a yes from before counts as no', () {
    const studio = {KnownBusinessKind.studio};
    expect(_shown(studio, yes: {'gives_sessions'}), containsAll(['approve_bookings', 'door_tablet']));
    final without = _shown(studio, yes: {'approve_bookings', 'door_tablet'});
    expect(without.intersection({'approve_bookings', 'door_tablet', 'several_rooms_or_sites'}), isEmpty);
    expect(const SetupAnswers({'approve_bookings', 'issue_invoices'}).settled, const SetupAnswers({'issue_invoices'}));
    expect(recommendSetupLevels(const SetupAnswers({'approve_bookings'}))[SetupProcess.community]!.level, 'basic');
    expect(recommendSetupLevels(const SetupAnswers({'several_rooms_or_sites'}))[SetupProcess.bookings]!.level, 'none');
  });

  test('a question is shown for a feature that is on or an answer already given; without a kind all are', () {
    const freelancer = {KnownBusinessKind.freelancer};
    expect(_shown(freelancer), isNot(contains('keeps_stock')));
    expect(_shown(freelancer, stored: {WorkspaceFeature.stockManagement}), contains('keeps_stock'));
    expect(_shown(freelancer, yes: {'association'}), contains('association'));
    expect(_shown({...freelancer, KnownBusinessKind.salon}), contains('keeps_stock'), reason: 'a further kind counts');
    expect(_shown(null, yes: {'books_places'}), setupQuestions.toSet());
  });

  test('the counter is asked only in a country with a till', () {
    const shop = {KnownBusinessKind.shop};
    expect(_shown(shop), contains('sells_at_counter'));
    expect(_shown(shop, country: 'US'), isNot(contains('sells_at_counter')));
    expect(_shown(shop, country: 'US', stored: {WorkspaceFeature.counterReceipts}), isNot(contains('sells_at_counter')));
  });

  test('the usual answer counts once the owner gives it; what a feature or the owner said before does not count again', () {
    final opening = setupOpeningOf(
      saved: null,
      stored: newBusinessOf(KnownBusinessKind.studio),
      kinds: {KnownBusinessKind.studio},
      country: 'FR',
    );
    expect(opening.sources['vat_registered'], SetupAnswerSource.kind);
    expect(
      confirmedSetupAnswers(opening, touched: {'vat_registered', 'issue_invoices'}, unknown: const {}),
      {'vat_registered'},
    );
    expect(confirmedSetupAnswers(opening, touched: {'vat_registered'}, unknown: {'vat_registered'}), isEmpty);
  });
}
