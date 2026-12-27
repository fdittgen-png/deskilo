// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A site meeting on a project, walked on a phone: it is typed with its own day and hour, afterwards it becomes time that
// can be invoiced, and the work of the project shows it once. An event has no field for a place, so the place stands in
// its name, as a person writes it today.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'project_walk_kit.dart';

/// The meeting, where it is held, and the note of the time that comes of it.
const _meeting = 'Site meeting', _place = 'cellar of the domaine', _note = '$_meeting, $_place';

void main() {
  testWidgets('on a phone, a site meeting of a project becomes its time, once', (tester) async {
    final w = await ProjectWalk.begin(tester);
    await w.enter(demoFreelancerSpaceId);
    await w.go('/money/projects/kessler-project-website?part=work', w.key('project-add-event'));

    // yesterday from half past two, an hour and a quarter
    await w.pressKey('project-add-event');
    await w.type('project-field-label', _meeting);
    await w.type('project-field-place', _place);
    await w.type('project-field-day', '12/05/2026');
    await w.type('project-field-minutes', '1:15');
    await w.pressKey('project-field-at');
    await w.press(find.byIcon(Icons.keyboard_outlined));
    final parts = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(EditableText));
    await w.until(parts);
    await tester.enterText(parts.first, '14');
    await tester.enterText(parts.last, '30');
    await tester.tap(find.text(MaterialLocalizations.of(tester.element(find.byType(TimePickerDialog))).okButtonLabel));
    await w.untilGone(find.byType(TimePickerDialog));
    await w.save('project-editor-save');
    final event = await w.entryNamed(_meeting);
    for (final said in ['12 May 2026', '14:30', _place, '1 h 15 min']) {
      await w.until(w.inEntry(event, said), reason: 'the event keeps its own day, hour, place and length');
    }

    // it took place: the event becomes time at a price
    await w.pressKey('project-entry-log-$event');
    await w.type('project-field-sell', '80');
    await w.save('project-editor-save');
    await w.until(w.inEntry(await w.entryNamed(_note), w.money('100.00')), reason: 'an hour and a quarter at 80');
    final time = await w.entryNamed(_note);
    for (final said in ['12 May 2026', '14:30', w.l10n.invoiceTabToInvoice]) {
      await w.until(w.inEntry(time, said), reason: 'the time stands on the day and at the hour of the meeting');
    }
    expect(w.key('project-entry-log-$event'), findsNothing, reason: 'the meeting is not there to be logged again');
    expect(tester.takeException(), isNull);
  });
}
