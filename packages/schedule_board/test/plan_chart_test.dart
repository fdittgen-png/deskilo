// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The chart of a project: what follows from a change is seen before it is let go, a task never waits for itself in a
// circle, and the list says in words what the chart draws.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import 'support.dart';

/// A shop to open: the survey and the permit before the works, the works before the opening; the sign has time.
PlanDraft _shop({List<TaskLink> more = const []}) => PlanDraft(
  start: tuesday - 1,
  worksOn: (day) => day.weekday <= 5,
  tasks: const [
    PlanTask(id: 'survey', days: 3),
    PlanTask(id: 'permit', days: 5),
    PlanTask(id: 'works', days: 4),
    PlanTask(id: 'sign', days: 2),
    PlanTask(id: 'opening', days: 0),
  ],
  links: [
    const TaskLink('survey', 'works'),
    const TaskLink('permit', 'works'),
    const TaskLink('works', 'opening'),
    const TaskLink('sign', 'opening'),
    ...more,
  ],
);

const _titles = {'survey': 'Survey', 'permit': 'Permit', 'works': 'Works', 'sign': 'Sign', 'opening': 'Opening'};

/// The chart with its host, which keeps the draft and what it was asked to save.
class _Host extends StatefulWidget {
  const _Host({
    required this.draft,
    this.deadline,
    this.form = BoardForm.resources,
    this.promised = const {},
    this.keeps = true,
    this.marks = const [],
  });

  final PlanDraft draft;
  final Day? deadline;
  final BoardForm form;
  final Map<String, Day> promised;
  final bool keeps;
  final List<PlanMark> marks;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late PlanDraft draft = widget.draft;
  late final controller = BoardController(anchor: tuesday, form: widget.form);
  final saved = <PlanEdit>[];
  final opened = <String>[];
  late final editing = BoardEditing<String>(
    apply: (change) async {
      final edit = draft.editFor(change, const UtcZone());
      saved.add(edit);
      if (widget.keeps) setState(() => draft = draft.after(edit));
      return Applied(undo: change.inverse);
    },
    rules: [withinRights, noCircle(() => draft)],
  );

  @override
  Widget build(BuildContext context) => PlanChart<String>(
    controller: controller,
    draft: draft,
    rows: [for (final MapEntry(:key, :value) in _titles.entries) BoardResource(id: key, title: value)],
    itemOf: (id, placement) =>
        item(id, placement, title: _titles[id], acts: id == 'opening' ? const {ItemAct.move, ItemAct.reassign} : every),
    deadline: widget.deadline,
    promised: widget.promised,
    marks: widget.marks,
    editing: editing,
    onOpen: (item) => opened.add(item.id),
  );
}

void main() {
  Rect bar(WidgetTester tester, String title) => tester.getRect(find.bySemanticsLabel(RegExp('^$title,')));
  double day(WidgetTester tester) => bar(tester, 'Survey').width / 3;
  _HostState host(WidgetTester tester) => tester.state(find.byType(_Host));

  Future<TestGesture> take(WidgetTester tester, Offset at, Offset by) async {
    final gesture = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
    await gesture.moveBy(by / 2);
    await tester.pump();
    await gesture.moveBy(by / 2);
    await tester.pump();
    return gesture;
  }

  testWidgets('a mark stands on its day by its name and moves neither the plan nor its end', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop(), deadline: tuesday + 12, marks: [PlanMark(tuesday + 1, 'Fair')]));
    expect(find.text('Ends Thu, Feb 12, 3 days before the deadline'), findsOneWidget);
    final mark = tester.getCenter(find.byTooltip('Fair')).dx, survey = bar(tester, 'Survey');
    expect(mark, moreOrLessEquals(survey.right - day(tester) / 2, epsilon: 2), reason: 'the third day of the survey');
  });

  testWidgets('what follows from a change is seen before it is let go', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop(), deadline: tuesday + 12));
    expect(find.text('Ends Thu, Feb 12, 3 days before the deadline'), findsOneWidget);
    final works = bar(tester, 'Works'), step = day(tester);

    final gesture = await take(tester, bar(tester, 'Permit').center, Offset(2 * step, 0));
    expect(find.text('Ends Mon, Feb 16, 4 days later, 1 day after the deadline'), findsOneWidget);
    expect(bar(tester, 'Works').left - works.left, moreOrLessEquals(2 * step, epsilon: 1));
    expect(host(tester).saved, isEmpty);

    await gesture.up();
    await tester.pump();
    final put = host(tester).saved.single as TaskPut;
    expect((put.task.id, put.task.notBefore, put.task.days), ('permit', tuesday + 1, 5));
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(find.text('Ends Thu, Feb 12, 3 days before the deadline'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a bar pulled at its end takes the working days it covers', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop()));
    final survey = bar(tester, 'Survey');
    final gesture = await take(tester, survey.centerRight - const Offset(2, 0), Offset(5 * day(tester), 0));
    await gesture.up();
    await tester.pump();
    final put = host(tester).saved.single as TaskPut;
    expect((put.task.days, put.task.notBefore), (6, null), reason: 'Monday to Monday without the weekend');
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a bar carried onto another row waits for that task, and never in a circle', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop()));
    Offset onto(String title, String other) => Offset(0, bar(tester, other).center.dy - bar(tester, title).center.dy);

    var gesture = await take(tester, bar(tester, 'Sign').center, onto('Sign', 'Survey'));
    expect(find.text('Starts after Survey'), findsOneWidget);
    expect(bar(tester, 'Sign').left, moreOrLessEquals(bar(tester, 'Survey').right, epsilon: 1));
    await gesture.up();
    await tester.pump();
    final linked = host(tester).saved.single as TaskLinked;
    expect((linked.link.from, linked.link.to, linked.added), ('survey', 'sign', true));

    gesture = await take(tester, bar(tester, 'Permit').center, onto('Permit', 'Works'));
    expect(find.text('They would wait for each other'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(host(tester).saved, hasLength(1));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a change on its way is drawn as done until the host has it', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop(), keeps: false));
    final works = bar(tester, 'Works');
    final gesture = await take(tester, bar(tester, 'Permit').center, Offset(day(tester), 0));
    await gesture.up();
    await tester.pump();
    expect(bar(tester, 'Works').left - works.left, moreOrLessEquals(day(tester), epsilon: 1));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('the keyboard carries a task a day further', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop()));
    for (var i = 0; i < 12 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    for (final key in [LogicalKeyboardKey.space, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.enter]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    expect((host(tester).saved.single as TaskPut).task.notBefore, tuesday);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('the list says the same in words', (tester) async {
    await pumpBoard(
      tester,
      _Host(draft: _shop(), form: BoardForm.list),
      size: const Size(390, 800),
    );
    expect(find.textContaining('Starts after Survey, Permit, Decides the end date'), findsOneWidget);
    expect(find.textContaining('2 days to spare'), findsOneWidget);
    await tester.tap(find.text('Sign'));
    expect(host(tester).opened, ['sign']);
  });

  testWidgets('tasks that wait in a circle are named, and still drawn', (tester) async {
    await pumpBoard(tester, _Host(draft: _shop(more: const [TaskLink('works', 'permit')])));
    expect(find.textContaining('These wait for one another:'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Works,')), findsOneWidget);
  });

  for (final form in [BoardForm.resources, BoardForm.list]) {
    for (final direction in TextDirection.values) {
      testWidgets('${form.name} fits a small phone with large text, ${direction.name}', (tester) async {
        await pumpBoard(
          tester,
          _Host(draft: _shop(), deadline: tuesday + 6, form: form, promised: {'opening': tuesday + 3}),
          size: const Size(320, 568),
          textScale: 2,
          direction: direction,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
