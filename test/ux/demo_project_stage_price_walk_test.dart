// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A stage at a fixed price, walked on a phone: Ada agrees an amount for a milestone, says that it is reached and who
// accepted it, and invoices it as one line; the hours that were worked for the stage are in that price and are not offered
// again.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart' show demoOpenHouseId;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'project_walk_kit.dart';

/// The stage, the work done for it, and who accepts it.
const _stage = 'Programme printed', _hours = 'Layout of the programme', _accepts = 'Marta Lumi';

void main() {
  testWidgets('on a phone, a stage at a fixed price is accepted and invoiced once, its hours with it', (tester) async {
    final w = await ProjectWalk.begin(tester, persona: DemoPersona.owner);
    const project = '/money/projects/$demoOpenHouseId';
    await w.go('$project?part=milestones', w.key('milestone-add'));
    await w.pressKey('milestone-add');
    await w.type('milestone-title', _stage);
    await w.type('milestone-weight', '10');
    await w.type('milestone-amount', '500');
    await w.pressKey('milestone-accepts');
    await w.save('milestone-save');
    await w.reach(find.text(_stage));

    // two hours are worked for the stage
    await w.go('$project?part=work', w.key('project-add-time'));
    await w.pressKey('project-add-time');
    await w.type('project-field-label', _hours);
    await w.type('project-field-minutes', '2:00');
    await w.type('project-field-sell', '70');
    await w.pressKey('project-field-milestone');
    await tester.tap(find.textContaining(_stage).last);
    await tester.pump(const Duration(milliseconds: 400));
    await w.save('project-editor-save');
    final hours = await w.entryNamed(_hours);

    // the stage is reached, and accepted with a name
    await w.go('$project?part=milestones', w.key('milestone-add'));
    await w.pressMilestone('achieve', _stage);
    await w.save('milestone-reach-save');
    await w.pressMilestone('accept', _stage);
    await w.type('milestone-accepted-by', _accepts);
    await w.save('milestone-reach-save');
    await w.reach(find.textContaining(_accepts), reason: 'the stage says who accepted it');

    // its price is one line of the draft, and no hour of it
    await w.pressMilestone('review', _stage);
    await w.pressKey('project-choice-create');
    await w.until(w.key('standalone-composer'));
    await w.checkDraft();
    await w.until(w.within('standalone-preview', find.textContaining(_stage)));
    await w.until(w.within('standalone-preview', find.textContaining(w.money('500.00'))));
    expect(w.within('standalone-preview', find.textContaining(_hours)), findsNothing);
    await w.issue();

    // afterwards the hours are part of the price: they cannot be billed a second time
    await w.go('$project?part=work', w.key('project-work-invoice'));
    await w.reach(w.key('project-entry-$hours'));
    expect(w.inEntry(hours, w.l10n.invoiceTabToInvoice), findsNothing);
    expect(w.key('project-entry-draft-$hours'), findsNothing, reason: 'no draft can be made of them');
    expect(tester.takeException(), isNull);
  });
}
