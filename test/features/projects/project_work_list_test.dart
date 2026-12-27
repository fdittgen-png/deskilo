// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work list of a project on its page: the filters in the address, the totals, what is said when nothing is left, the
// file and the way to an invoice with the ticked rows.
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'projects_fixture.dart';

const _work = '/money/projects/p-1?part=work';

/// A Tuesday; the week of the tests' business begins on Monday 21 December.
final _clock = FixedClock(DateTime.utc(2026, 12, 22, 9));

/// A ready time of this week, one of before, a sale on an invoice, and an event.
FakeProjectDoor _door() => FakeProjectDoor(
  entries: [
    entry('t-1', 'Time', minutes: 60)..addAll({'day': '2026-12-21', 'state': 'ready'}),
    entry('t-2', 'Time', supplier: 's-1')..addAll({'state': 'ready', 'cost': null, 'cost_net': 40}),
    entry('s-1', 'Sale', sell: 200, invoice: 'd-1')..addAll({'state': 'invoiced'}),
    entry('e-1', 'Event', sell: null),
  ],
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the work of the project at [at] on a page [width] wide.
Future<void> _open(
  WidgetTester tester, {
  FakeProjectDoor? door,
  String at = _work,
  double width = 768,
  Set<WorkspacePermission> also = const {},
  Set<WorkspaceFeature> features = const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.serviceCategories},
  String lang = 'en',
}) async {
  if (lang != 'en') await tester.runAsync(() => loadAppLocalizations(Locale(lang)));
  await pumpProjects(
    tester,
    door ?? _door(),
    at: at,
    size: Size(width, 2400),
    clock: _clock,
    locale: Locale(lang),
    permissions: {WorkspacePermission.issueInvoices, ...also},
    features: features,
  );
}

/// The address the page shows.
Uri _address(WidgetTester tester) => GoRouter.of(tester.element(_key('project-tabs'))).state.uri;

/// The ids of the rows shown, from the top.
List<String> _rows(WidgetTester tester) => [
  for (final id in ['t-1', 't-2', 's-1', 'e-1'])
    if (_key('project-entry-$id').evaluate().isNotEmpty) id,
];

void main() {
  testWidgets('this week narrows the rows and the totals, stands in the address and is cleared again', (tester) async {
    await _open(tester);
    expect(_rows(tester), hasLength(4));
    expect(_key('project-work-clear'), findsNothing);
    expect(find.descendant(of: _key('project-work-totals'), matching: find.text('€400.00')), findsOneWidget);
    expect(find.text('By work day'), findsOneWidget);

    await tester.tap(_key('project-period-week'));
    await settle(tester);
    expect(_address(tester).queryParameters, {'part': 'work', 'from': '2026-12-21', 'to': '2026-12-27'});
    expect(_rows(tester), ['t-1']);
    expect(find.descendant(of: _key('project-work-totals'), matching: find.text('€80.00')), findsOneWidget);

    await tester.tap(_key('project-work-clear'));
    await settle(tester);
    expect(_address(tester).toString(), _work);
    expect(_rows(tester), hasLength(4));
  });

  testWidgets('a help symbol opens the part of the guide about the list', (tester) async {
    for (final width in [390.0, 1440.0]) {
      await _open(tester, width: width);
      final dot = find.descendant(of: _key('project-work-filters'), matching: find.byType(HelpDot));
      expect(tester.widget<HelpDot>(dot).anchor, 'user.invoicing.project-report');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a link opens the list as it was narrowed', (tester) async {
    await _open(tester, at: '$_work&kind=sale&state=invoiced');
    expect(_rows(tester), ['s-1']);
  });

  testWidgets('the days are chosen from the calendar, which is left again without a change', (tester) async {
    await _open(tester, at: '$_work&from=2026-12-21&to=2026-12-27');
    await tester.tap(_key('project-period-days'));
    await settle(tester);
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(DateRangePickerDialog))).pop();
    await settle(tester);
    expect(_rows(tester), ['t-1']);
  });

  testWidgets('a phone has one button with the number of filters, and a sheet behind it', (tester) async {
    await _open(tester, at: '$_work&kind=time', width: 390);
    expect(_key('project-period-week'), findsNothing);
    expect(find.text('Filter (1)'), findsOneWidget);
    await tester.tap(_key('project-work-filter'));
    await settle(tester);
    await tester.tap(_key('project-period-week'));
    await settle(tester);
    await tester.tap(_key('board-filters-close'));
    await settle(tester);
    expect(find.text('Filter (2)'), findsOneWidget);
    expect(_rows(tester), ['t-1']);
  });

  testWidgets('a milestone and a person that are gone are said and leave the list empty', (tester) async {
    await _open(
      tester,
      at: '$_work&milestone=ms-9&person=m-9',
      features: const {
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.projectMilestones,
      },
    );
    expect(find.text('This milestone is no longer there.'), findsOneWidget);
    expect(find.text('This person is no longer on the project.'), findsOneWidget);
    expect(_key('project-work-none'), findsOneWidget);
    await tester.tap(_key('project-work-clear'));
    await settle(tester);
    expect(_rows(tester), hasLength(4));
  });

  testWidgets('nothing recorded, and work that could not be read, are said apart', (tester) async {
    await _open(tester, door: FakeProjectDoor());
    expect(_key('project-work-empty'), findsOneWidget);
    expect(_key('project-work-none'), findsNothing);

    final door = _door()..refused.add('entries');
    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, door: door);
    expect(_key('project-work-empty'), findsNothing);
    expect(_key('project-work-none'), findsNothing);
    door.refused.clear();
    await tester.tap(_key('projects-retry').last);
    await settle(tester);
    expect(_rows(tester), hasLength(4));
  });

  testWidgets('only a ready row can be ticked, and the ticked ones open the selection', (tester) async {
    await _open(tester);
    AppCheckbox box(String id) => tester.widget<AppCheckbox>(_key('project-entry-tick-$id'));
    expect(box('s-1').onChanged, isNull);
    expect(box('e-1').onChanged, isNull);
    expect(find.byTooltip('Only time and sales go on an invoice.'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_key('project-work-invoice')).onPressed, isNull);

    await tester.tap(_key('project-entry-tick-t-2'));
    await settle(tester);
    await tester.tap(find.text('Invoice selected (1)'));
    await settle(tester);
    bool? chosen(String id) => tester.widget<AppCheckbox>(_key('project-choice-$id')).value;
    expect(chosen('t-1'), isFalse);
    expect(chosen('t-2'), isTrue);
  });

  testWidgets('cost and the file follow the rights of the person', (tester) async {
    await _open(tester);
    expect(find.text('Cost before VAT'), findsNothing);
    expect(_key('project-work-export'), findsNothing);
    expect(find.textContaining('Work done by suppliers is not in this list'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, also: {WorkspacePermission.managePurchases, WorkspacePermission.exportData});
    expect(find.text('Cost before VAT'), findsOneWidget);
    expect(find.text('€60.00'), findsOneWidget);
    expect(_key('project-work-export'), findsOneWidget);
    expect(find.textContaining('Work done by suppliers is not in this list'), findsNothing);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.round()} with large text in German nothing is cut off', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, width: width, lang: 'de', at: '$_work&from=2026-12-01');
      expect(tester.takeException(), isNull);
      expect(find.text('Nach Arbeitstag'), findsOneWidget);
    });
  }
}
