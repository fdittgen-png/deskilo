// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Each card on "Validation rules" says who can decide under it now: the people by name, only the reader, who then
// decides their own, or that the rule asks for more people than there are. Somebody without a login is nobody.
import 'package:deskilo/features/events/domain/rule_reach.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/presentation/rule_deciders_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/validation_settings.dart';

/// The rule everything falls back to, for [required] people.
ValidationPolicy _rule({int required = 1}) => ValidationPolicy(
  workspaceId: 'ws-1',
  eventType: null,
  requiredCount: required,
  adminsMayValidate: true,
  eligibleAdminIds: const [],
  ownerRequired: false,
);

/// The lines of all the cards, once each.
Set<String> _said(WidgetTester tester) => {
  for (final t in tester.widgetList<Text>(find.byKey(const ValueKey('validation-policy-who-now')))) t.data!,
};

void main() {
  testWidgets('the people who can decide are named', (tester) async {
    await pumpValidationSettings(tester, policies: [_rule()]);
    expect(_said(tester), {'Can decide now: Flo, Ana, Bo'});
  });

  for (final width in const [390.0, 1440.0]) {
    testWidgets('${width.toInt()} px: alone, the owner reads that they decide their own', (tester) async {
      await pumpValidationSettings(
        tester,
        policies: [_rule()],
        // kept without a login: nobody who could decide
        otherMembers: [admin('member-2').copyWith(userId: '')],
        size: Size(width, 9000),
      );
      expect(_said(tester), {'Only you: you decide your own'});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a rule for two people beside one person is said to be short', (tester) async {
    await pumpValidationSettings(tester, policies: [_rule(required: 2)], otherMembers: const []);
    expect(_said(tester), {'2 approvals, but only 1 person can approve'});
  });

  test('five names at most, then how many more; invented names while filming', () {
    final l10n = AppLocalizationsEn();
    final people = <Decider>[for (var i = 0; i < 7; i++) (id: 'm$i', isOwner: i == 0, isAdmin: true)];
    final names = {for (var i = 0; i < 7; i++) 'm$i': 'Person$i'};
    expect(
      ruleDecidersText(l10n, _rule(), people, names: names, me: 'm0'),
      'Can decide now: Person0, Person1, Person2, Person3, Person4 and 2 more people',
    );
    expect(
      ruleDecidersText(l10n, _rule(), people, names: names, me: 'm0', filming: true),
      isNot(contains('Person0')),
    );
  });
}
