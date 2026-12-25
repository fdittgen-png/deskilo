// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3702 -- a business that books no places is not given place booking by an
// unrelated answer: only the question whether people book a place raises its
// bookings level, meeting rooms come on top of it, and one answer names only
// the processes whose rules read it.
import 'package:deskilo/features/workspace/domain/setup_level_rules.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_opening.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/setup_answer_combinations.dart';

SetupAnswers _only(String question) =>
    const SetupAnswers().withAnswer(question, yes: true);

void main() {
  test('a studio without places answering "public page: yes" keeps bookings '
      'none and gets the public page', () {
    final r = recommendSetupLevels(_only('public_page'));
    expect(r[SetupProcess.bookings]!.level, 'none');
    expect(r[SetupProcess.bookings]!.reason, 'books_no_places');
    expect(r[SetupProcess.presentation]!.level, 'public');
    // The same answer for a business that books places keeps its places.
    final books = recommendSetupLevels(const SetupAnswers({'books_places', 'public_page'}));
    expect(books[SetupProcess.bookings]!.level, 'simple');
    expect(books[SetupProcess.bookings]!.reason, 'shared_places');
  });

  test('meeting rooms come only where places are booked; a tablet gives no level', () {
    String bookings(Set<String> yes) => recommendSetupLevels(SetupAnswers(yes))[SetupProcess.bookings]!.level;
    expect(bookings({'several_rooms_or_sites'}), 'none');
    expect(bookings({'books_places', 'several_rooms_or_sites'}), 'resources');
    expect(bookings({'gives_sessions', 'door_tablet'}), 'none');
  });

  test('an answer names only the processes whose rules read it, with the level its yes calls for', () {
    expect(setupLevelsNaming('public_page'), {SetupProcess.presentation: 'public'});
    expect(setupLevelsNaming('tracks_purchases'), {SetupProcess.money: 'invoices', SetupProcess.purchases: 'full'});
    expect(setupLevelsNaming('keeps_stock'), {SetupProcess.money: 'invoices', SetupProcess.purchases: 'expenses'});
    expect(setupLevelsNaming('door_tablet'), isEmpty);
  });

  test('every combination of answers gives a vector without gaps, and places only to who books them', () {
    for (final answers in everySetupAnswers()) {
      final vector = {
        for (final MapEntry(key: p, value: r) in recommendSetupLevels(answers).entries) p: r.level,
      };
      expect(setupVectorGaps(vector), isEmpty, reason: '$answers');
      expect(vector[SetupProcess.bookings] == 'none', !answers['books_places'], reason: '$answers');
    }
  });

  test('a recomputed level is never set below what a kept level needs', () {
    // Tax stays at VAT (it needs invoices); the answers would lower money.
    const answers = SetupAnswers();
    final recommended = recommendSetupLevels(answers);
    expect(recommended[SetupProcess.money]!.level, 'none');
    final candidate = {
      for (final p in SetupProcess.values) p: recommended[p]!.level,
      SetupProcess.tax: 'vat',
    };
    final checked = holdRecomputedAtNeeds(candidate, {SetupProcess.money});
    expect(
      const SetupLevelRules(setupLevels).rank(SetupProcess.money, checked.vector[SetupProcess.money]!),
      greaterThanOrEqualTo(const SetupLevelRules(setupLevels).rank(SetupProcess.money, 'invoices')),
    );
    expect(checked.held[SetupProcess.money]!.by, SetupProcess.tax);
    expect(setupVectorGaps(checked.vector), isEmpty);
    // A recomputed level that already meets the need is not touched.
    final fine = holdRecomputedAtNeeds({
      ...candidate,
      SetupProcess.money: 'invoices',
    }, {SetupProcess.money});
    expect(fine.held, isEmpty);
  });

  test('a business that books places with one first-level feature off is not '
      'told it books none (#3702)', () {
    // the `simple` level is not reached, but the business books places: that is what the questions open with
    final opening = setupOpeningOf(saved: null, stored: {WorkspaceFeature.placeBooking}, kinds: null);
    final r = recommendSetupLevels(opening.answers);
    expect(r[SetupProcess.bookings]!.level, 'simple');
    expect(r[SetupProcess.bookings]!.reason, 'shared_places');
  });
}
