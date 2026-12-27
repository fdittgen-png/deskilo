// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The walk of a person who works alone: Bruno's own business has a project, he times his work on it, and what he timed
// becomes an invoice of which the customer pays a part first.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'project_walk_kit.dart';

const _project = '/money/projects/kessler-project-website';

/// The work Bruno times, typed as he types it.
const _work = 'Menu of the wines';

/// Walks from the first press on the timer to what the customer still owes, in a window of [size] and in [language].
Future<void> walkAlone(WidgetTester tester, {required Size size, required String language}) async {
  final w = await ProjectWalk.begin(tester, size: size, language: language);
  await w.enter(demoFreelancerSpaceId);

  // the business has never timed work: the page says so and leads to the switch
  await w.go('/time', find.text(w.l10n.closedPageSwitchOn));
  await tester.tap(find.text(w.l10n.closedPageSwitchOn));
  await w.pressOneOf('feature-projectTime', 'features-table-switch-projectTime');

  // who works on the project, and at which rate
  await w.go('$_project?part=team', w.key('project-team-add'));
  await w.pressKey('project-team-add');
  await w.type('project-field-label', 'Design');
  await w.pressKey('project-field-worker');
  await tester.tap(find.text('Bruno Kessler').last);
  await w.save('project-editor-save');
  await w.press(w.keyFrom('project-team-rate-set-'));
  await w.type('project-team-rate-field', '60');
  await w.save('project-team-rate-save');

  // the timer runs and stops; nothing is counted before it is saved
  await w.go('/time', w.key('member-timer-start'));
  await w.pressKey('member-timer-start');
  await w.until(w.key('member-timer-running'));
  await w.pressKey('member-timer-stop');
  await w.untilGone(w.key('member-timer-running'));
  await w.until(find.text(w.l10n.memberTimerUnsaved));
  await w.press(w.keyFrom('member-timer-finish-'));
  await w.type('member-time-minutes', '1:30');
  await w.type('member-time-label', _work);
  await w.save('member-time-save');
  await w.untilGone(w.keyFrom('member-timer-draft-'), reason: 'saved time is no draft any more');

  // it stands on the work of the project, at the rate of the team, ready to invoice
  await w.go('$_project?part=work', w.key('project-tabs'));
  final entry = await w.entryNamed(_work);
  await w.until(w.inEntry(entry, w.l10n.invoiceTabToInvoice));
  await w.until(w.inEntry(entry, w.money('90.00')), reason: 'an hour and a half at 60');

  // this work alone becomes the draft, and the draft the invoice
  await w.pressKey('project-entry-tick-$entry');
  await w.invoiceSelected();
  await w.checkDraft();
  await w.until(w.within('standalone-preview', find.textContaining(_work)));
  expect(w.within('standalone-preview', find.textContaining('Page texts')), findsNothing, reason: 'it was not chosen');
  await w.until(w.within('standalone-preview', find.textContaining(w.money('108.00'))), reason: '20 % VAT');
  await w.issue();

  // a part is paid; the page names what is left
  await w.pressKey('invoice-page-receive');
  await w.type('invoice-payment-amount', '40');
  await w.until(w.within('invoice-payment-outcome', find.textContaining(w.money('68.00'))));
  await w.save('invoice-payment-save');
  await w.until(w.key('invoice-page-part-settled'), reason: 'the invoice says that a part is paid');
  await w.until(w.within('invoice-page-part-settled', find.textContaining(w.money('40.00'))));
  await w.until(w.within('invoice-page-part-settled', find.textContaining(w.money('68.00'))));
  expect(tester.takeException(), isNull);
}
