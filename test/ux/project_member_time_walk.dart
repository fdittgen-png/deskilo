// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The walk of time a member records on a project of the reference business: Ada sends it back with a reason, Bruno reads
// it, corrects his time and sends it again, and once Ada accepts it the project can invoice it.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart' show demoOpenHouseId;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'project_walk_kit.dart';

/// What Bruno writes first, why Ada sends it back, and what he writes then.
const _first = 'Chairs for the talk', _why = 'Which talk?', _then = 'Chairs for the talk of Ada';

/// Walks from the form of the member to the work of the project, in a window of [size] and in [language].
Future<void> walkMemberTime(WidgetTester tester, {required Size size, required String language}) async {
  final w = await ProjectWalk.begin(tester, size: size, language: language);

  /// Whether the time [id] says [text] on the page of the member.
  Finder says(String id, String text) => w.within('member-time-$id', find.textContaining(text));

  await w.go('/time', w.key('member-time-add'));
  await w.pressKey('member-time-add');
  await w.type('member-time-minutes', '2:00');
  await w.type('member-time-label', _first);
  await w.save('member-time-save');
  final id = await w.memberTimeNamed(_first);
  await w.until(says(id, w.l10n.eventOutcomePending));

  // Ada finds it among what waits for her, and says why she sends it back
  await w.viewAs(DemoPersona.owner);
  final asked = await w.openDecision(_first);
  await w.pressKey('pending-decisions-section-event-reject-$asked');
  await w.type('decline-reason', _why);
  await w.save('decline-send');
  await w.untilGone(w.key('pending-decisions-section-event-reject-$asked'), reason: 'it is decided');

  // Bruno reads her words, corrects the same time and sends it again
  await w.viewAs(DemoPersona.member);
  await w.go('/time', w.key('member-time-$id'));
  await w.until(says(id, _why), reason: 'the reason stands on the time');
  await w.pressKey('member-time-correct-$id');
  await w.type('member-time-label', _then);
  await w.save('member-time-save');
  await w.until(says(id, _then));
  await w.until(says(id, w.l10n.eventOutcomePending));
  expect(says(id, _why), findsNothing, reason: 'the words were about what was sent before');

  // Ada accepts it, and now it is work of the project that can be invoiced
  await w.viewAs(DemoPersona.owner);
  final again = await w.openDecision(_then);
  await w.pressKey('pending-decisions-section-event-accept-$again');
  await w.untilGone(w.key('pending-decisions-section-event-accept-$again'), reason: 'it is decided');
  await w.go('/money/projects/$demoOpenHouseId?part=work', w.key('project-tabs'));
  expect(await w.entryNamed(_then), id, reason: 'it is the time that was corrected, not a second one');
  await w.until(w.inEntry(id, w.l10n.invoiceTabToInvoice));
  await w.pressKey('project-entry-tick-$id');
  await w.pressKey('project-work-invoice');
  await w.until(w.key('project-choice-$id'), reason: 'the choice of what to invoice offers it');
  expect(tester.takeException(), isNull);
}
