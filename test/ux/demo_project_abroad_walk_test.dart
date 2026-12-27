// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two projects for one customer in Germany, walked on a phone: general services and work on a building. The form says
// that the kind of service decides which country's VAT applies, and the drafts differ as the app's own rules answer: the
// customer owes the VAT of the one, the business charges its own on the other. What is right for a building in a third
// country is not decided here.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'project_walk_kit.dart';

/// The customer abroad, a business with a VAT number.
const _customer = 'Lindner Beratung';

/// Files the project [title] that supplies [supply], sells [work] on it for 1,000 and has its draft checked.
Future<void> _draft(ProjectWalk w, {required String title, required String supply, required String work}) async {
  final tester = w.tester;

  /// Chooses [choice] in the field [field] of the open form.
  Future<void> choose(String field, String choice) async {
    await w.pressKey(field);
    await w.until(find.text(choice));
    await tester.tap(find.text(choice).last);
    await tester.pump(const Duration(milliseconds: 400));
  }

  await w.go('/money/projects', w.key('projects-new'));
  await w.pressKey('projects-new');
  await w.type('project-field-label', title);
  await choose('project-field-customer', _customer);
  await w.pressKey('project-more');
  await w.until(find.text(w.l10n.projectsSupplyWhy), reason: 'the form says what the choice is for');
  if (supply != w.l10n.projectsSupplyGeneral) await choose('project-field-supply', supply);
  await w.save('project-editor-save');
  await w.until(w.key('project-tabs'), reason: 'the new project opens');

  await tester.tap(w.within('project-tabs', find.text(w.l10n.projectsTabWork)));
  await w.pressKey('project-add-sale');
  await w.type('project-field-label', work);
  await w.type('project-field-sell', '1000');
  await w.save('project-editor-save');
  await w.pressKey('project-entry-tick-${await w.entryNamed(work)}');
  await w.invoiceSelected();
  await w.checkDraft();
}

void main() {
  testWidgets('on a phone, the kind of service decides the VAT of a customer abroad, and the page says so', (
    tester,
  ) async {
    final w = await ProjectWalk.begin(tester);
    await w.enter(demoFreelancerSpaceId);

    /// The words [text] in what the server made of the open draft.
    Finder checked(String text) => w.within('standalone-preview', find.textContaining(text));

    await _draft(w, title: 'Barn in Baden', supply: w.l10n.projectsSupplyProperty, work: 'New roof beams');
    await w.until(checked('New roof beams'));
    await w.until(checked(w.money('200.00')), reason: 'work on a building: the VAT of the business, at its usual rate');
    await w.until(checked(w.money('1,200.00')));

    await w.pressKey('standalone-close');
    await _draft(w, title: 'Shop in Baden', supply: w.l10n.projectsSupplyGeneral, work: 'Advice on the shop');
    await w.until(checked('Advice on the shop'));
    await w.until(checked(w.money('0.00')));
    expect(checked(w.money('200.00')), findsNothing, reason: 'the customer owes the VAT of a general service');
    expect(checked(w.money('1,200.00')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
