// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody else's time away on their record: reported and ended by whoever manages the members, and the sections of the
// record each reader has.
import 'package:deskilo/features/members/domain/member_page_sections.dart';
import 'package:deskilo/features/sessions/presentation/person_absences.dart';
import 'package:deskilo/features/sessions/providers/member_absence_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'employment_kit.dart' show person, scrolling, settle, space;

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  for (final width in [390.0, 1024.0, 1440.0]) {
    testWidgets('a person is reported away and ended again, named in the titles, at $width', (t) async {
      final kept = InMemoryMemberAbsences(
        now: () => kTestNow,
        reader: () => (memberId: 'member-1', manages: true, plans: false, decides: true),
        practitionerOf: (_) => null,
        sessionsOf: (_, _, _) async => const [],
      );
      await pumpApp(
        t,
        scrolling(const PersonAbsences(workspaceId: space, person: (memberId: person, name: 'Mia Berg'))),
        size: Size(width, 900),
        overrides: [
          ...standardTestOverrides(),
          absencesOnProvider.overrideWithValue(true),
          memberAbsencePortProvider.overrideWithValue(kept),
        ],
      );
      await settle(t);
      expect(_key('person-absences-none'), findsOneWidget);
      await t.tap(_key('person-absence-report'));
      await settle(t);
      expect(find.text('Report Mia Berg away now'), findsNWidgets(2));
      await t.tap(_key('absence-kind-sick'));
      await settle(t);
      await t.tap(_key('absence-report-send'));
      await settle(t);
      final days = (from: kTestNow.subtract(const Duration(days: 2)), to: kTestNow.add(const Duration(days: 2)));
      final stored = (await kept.absences(space, from: days.from, to: days.to)).single;
      expect(stored.memberId, person);
      // the record tells that the person is away and never why
      expect(find.textContaining('Sick'), findsNothing);
      await t.tap(_key('absence-extend-${stored.id}'));
      await settle(t);
      expect(find.text('Mia Berg stays away longer'), findsWidgets);
      expect(find.textContaining('Your absence'), findsNothing);
      expect(find.text('Mia Berg is reported away.'), findsOneWidget);
      Navigator.of(t.element(_key('absence-extend-send'))).pop();
      await settle(t);
      await t.tap(_key('absence-back-${stored.id}'));
      await settle(t);
      await t.tap(_key('absence-back-send'));
      await settle(t);
      expect(_key('person-absences-none'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  test('the absences stand on the record for whoever manages the members, for an active member who is not oneself', () {
    Set<MemberPageSection> of({bool manages = true, bool self = false, bool active = true, bool pay = false}) =>
        memberPageSections(
          MemberPageFacts(
            isSelf: self,
            viewerIsMember: true,
            memberActive: active,
            managesAbsences: manages,
            seesEmployment: pay,
          ),
        );
    expect(of(), {MemberPageSection.absences});
    expect(of(manages: false), isEmpty);
    expect(of(self: true), isEmpty);
    expect(of(active: false), isEmpty);
    expect(of(manages: false, active: false, pay: true), {MemberPageSection.employment});
  });
}
