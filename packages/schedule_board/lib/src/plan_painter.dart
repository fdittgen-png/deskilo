// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'plan_chart.dart';
import 'words.dart';

/// A plan as its views show it.
@immutable
class PlanSight {
  const PlanSight({
    required this.draft,
    required this.plan,
    required this.range,
    required this.deadline,
    required this.promised,
    this.marks = const [],
  });

  final PlanDraft draft;
  final Plan plan;

  /// The days drawn.
  final DayRange range;
  final Day? deadline;

  /// The days milestones were first promised for.
  final Map<String, Day> promised;

  /// The days that count for the project beside its tasks.
  final List<PlanMark> marks;

  /// Whether [id] is a day, not work.
  bool isMilestone(String id) => draft.tasks.any((task) => task.id == id && task.days == 0);

  /// The first promise for the milestone [id], when it is no longer kept.
  Day? broken(String id) => promised[id] == plan.tasks[id]?.finish ? null : promised[id];
}

/// Under the bars: the days nobody works, months and weeks, today and the deadline, the days a task can still slip, the
/// first promises, and the links with the path that decides the end above the others.
class PlanPainter extends CustomPainter {
  PlanPainter({
    required this.sight,
    required this.rects,
    required this.tops,
    required this.now,
    required this.firstWeekday,
    required this.scheme,
    required this.direction,
  });

  final PlanSight sight;

  /// Where each task lies.
  final Map<String, Rect> rects;
  final List<double> tops;
  final WallTime now;
  final int firstWeekday;
  final ColorScheme scheme;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    if (direction == TextDirection.rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final PlanSight(:draft, :plan, :range) = sight;
    final extent = size.width / range.length;
    double x(Day day) => day.since(range.first) * extent;
    void upright(double at, Paint pen) => canvas.drawLine(Offset(at, 0), Offset(at, size.height), pen);

    final shade = Paint()..color = scheme.onSurface.withValues(alpha: 0.04);
    final strong = Paint()..color = scheme.outlineVariant;
    final faint = Paint()..color = scheme.outlineVariant.withValues(alpha: 0.4);
    for (final day in range.days) {
      if (extent >= 4 && !draft.worksOn(day)) canvas.drawRect(Rect.fromLTWH(x(day), 0, extent, size.height), shade);
      if (day.dayOfMonth == 1) {
        upright(x(day), strong);
      } else if (day.weekday == firstWeekday && extent >= 4) {
        upright(x(day), faint);
      }
    }
    for (final top in tops) {
      canvas.drawLine(Offset(0, top), Offset(size.width, top), faint);
    }
    if (range.contains(now.day)) upright(x(now.day) + now.minute / minutesPerDay * extent, todayPen(scheme));
    for (final mark in sight.marks) {
      upright(x(mark.day) + extent / 2, faint);
    }
    if (sight.deadline case final deadline?) upright(x(deadline + 1), criticalPen(scheme));

    for (final MapEntry(key: id, value: rect) in rects.entries) {
      final task = plan.tasks[id]!;
      if (task.slack > 0 && !task.done) {
        final to = x(task.latest + 1), y = rect.bottom - 1;
        canvas
          ..drawLine(Offset(rect.right, y), Offset(to, y), sparePen(scheme))
          ..drawLine(Offset(to, y - 6), Offset(to, y + 1), sparePen(scheme));
      }
      if (sight.broken(id) case final promised?) {
        Diamond(
          color: scheme.outline,
          hollow: true,
        ).paintAt(canvas, Offset(x(promised + 1), rect.center.dy), rect.height);
      }
    }
    final pen = Paint()
      ..color = scheme.outline
      ..strokeWidth = 1.2;
    for (final link in draft.links) {
      if (!plan.criticalLinks.contains(link)) _link(canvas, link, pen);
    }
    for (final link in plan.criticalLinks) {
      _link(canvas, link, criticalPen(scheme));
    }
  }

  static Paint todayPen(ColorScheme scheme) => Paint()
    ..color = scheme.onSurface
    ..strokeWidth = 1.5;

  static Paint criticalPen(ColorScheme scheme) => Paint()
    ..color = scheme.error
    ..strokeWidth = 2;

  static Paint sparePen(ColorScheme scheme) => Paint()
    ..color = scheme.outline
    ..strokeWidth = 2;

  /// The rectangle a link holds on to: a milestone only by the middle of its diamond.
  Rect? _hold(String id) => switch (rects[id]) {
    final rect? when sight.isMilestone(id) => Rect.fromLTRB(rect.center.dx, rect.top, rect.center.dx, rect.bottom),
    final rect => rect,
  };

  void _link(Canvas canvas, TaskLink link, Paint pen) {
    final a = _hold(link.from), b = _hold(link.to);
    if (a == null || b == null) return;
    final (atEnd, toStart) = switch (link.kind) {
      LinkKind.finishToStart => (true, true),
      LinkKind.startToStart => (false, true),
      LinkKind.finishToFinish => (true, false),
      LinkKind.startToFinish => (false, false),
    };
    final from = Offset(atEnd ? a.right : a.left, a.center.dy), to = Offset(toStart ? b.left : b.right, b.center.dy);
    final down = to.dy > from.dy, path = Path()..moveTo(from.dx, from.dy);
    final Offset tip, back;
    if (atEnd && toStart && to.dx >= from.dx - 1) {
      // on to the start of the next one, and into it from above or below
      tip = Offset(to.dx + math.min(8, b.width / 2), down ? b.top : b.bottom);
      back = Offset(0, down ? -1 : 1);
      path.lineTo(tip.dx, from.dy);
    } else {
      // out, along the gap between the rows, and into it from the side
      final out = from.dx + (atEnd ? 6 : -6),
          into = to.dx + (toStart ? -10 : 10),
          gap = down ? b.top - 6 : b.bottom + 6;
      tip = to;
      back = Offset(toStart ? -1 : 1, 0);
      path
        ..lineTo(out, from.dy)
        ..lineTo(out, gap)
        ..lineTo(into, gap)
        ..lineTo(into, to.dy);
    }
    final foot = tip + back * 7, aside = Offset(back.dy, back.dx) * 4;
    path.lineTo(foot.dx, foot.dy);
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = pen.color
          ..strokeWidth = pen.strokeWidth
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(Path()..addPolygon([tip, foot + aside, foot - aside], true), Paint()..color = pen.color);
  }

  @override
  bool shouldRepaint(PlanPainter old) =>
      old.sight != sight || old.rects != rects || old.scheme != scheme || old.direction != direction;
}

/// A milestone: filled where it is due, hollow where it was first promised.
class Diamond extends CustomPainter {
  const Diamond({required this.color, this.hollow = false});

  final Color color;
  final bool hollow;

  void paintAt(Canvas canvas, Offset center, double extent) {
    final reach = extent / 2 - 2;
    canvas.drawPath(
      Path()..addPolygon([
        center - Offset(0, reach),
        center + Offset(reach, 0),
        center + Offset(0, reach),
        center - Offset(reach, 0),
      ], true),
      Paint()
        ..color = color
        ..style = hollow ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = 1.5,
    );
  }

  @override
  void paint(Canvas canvas, Size size) => paintAt(canvas, size.center(Offset.zero), size.shortestSide);

  @override
  bool shouldRepaint(Diamond old) => old.color != color || old.hollow != hollow;
}

/// What the signs of the chart mean, those that are on it.
class PlanLegend extends StatelessWidget {
  const PlanLegend({required this.sight, super.key});

  final PlanSight sight;

  @override
  Widget build(BuildContext context) {
    final words = BoardScope.wordsOf(context), theme = Theme.of(context), scheme = theme.colorScheme;
    final tasks = sight.plan.tasks.values;
    Widget sign(CustomPainter painter, String name) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(painter: painter, size: const Size(20, 16)),
        const SizedBox(width: 6),
        Text(name, style: theme.textTheme.labelMedium),
      ],
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        spacing: 20,
        children: [
          if (tasks.any((task) => task.critical)) sign(_Stroke(PlanPainter.criticalPen(scheme)), words.critical),
          if (tasks.any((task) => task.slack > 0 && !task.done))
            sign(_Stroke(PlanPainter.sparePen(scheme)), words.spare),
          if (sight.range.contains(BoardScope.todayOf(context)))
            sign(_Stroke(PlanPainter.todayPen(scheme), upright: true), words.today),
          if (sight.deadline != null) sign(_Stroke(PlanPainter.criticalPen(scheme), upright: true), words.deadline),
          if (sight.promised.keys.any((id) => sight.broken(id) != null))
            sign(Diamond(color: scheme.outline, hollow: true), words.promised),
        ],
      ),
    );
  }
}

class _Stroke extends CustomPainter {
  const _Stroke(this.pen, {this.upright = false});

  final Paint pen;
  final bool upright;

  @override
  void paint(Canvas canvas, Size size) => upright
      ? canvas.drawLine(size.topCenter(Offset.zero), size.bottomCenter(Offset.zero), pen)
      : canvas.drawLine(size.centerLeft(Offset.zero), size.centerRight(Offset.zero), pen);

  @override
  bool shouldRepaint(_Stroke old) => old.pen.color != pen.color || old.upright != upright;
}
