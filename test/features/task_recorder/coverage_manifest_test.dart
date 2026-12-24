// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1881 — the coverage manifest is complete and alive: every route the
// router classifies has exactly one row and every row a route; excluded
// rows name their protected category and planned rows their owner; and
// every registered action is called from a real seam outside the
// recorder (a dead identifier fails here, not in a field report).
import 'dart:io';

import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/domain/coverage_manifest.dart';
import 'package:deskilo/features/task_recorder/presentation/route_classification.dart';
import 'package:flutter_test/flutter_test.dart';

/// Actions no form calls, each for a stated reason.
const Map<String, String> _notCalledFromForms = {
  RecorderActions.recorderControl:
      'the recorder\'s own controls: registered so they can be refused',
  RecorderActions.calendarCancelReservation:
      'the calendar opens a booking, and the booking\'s own sheet records the '
      'cancelling: kept so that an older recording still says what was done',
};

void main() {
  test('one row per routed path, both ways', () {
    final routes = routeRules.map((r) => r.pattern).toList();
    final rows = routeCoverage.map((r) => r.route).toList();
    expect(rows.toSet().length, rows.length, reason: 'a route listed twice');
    expect(
      rows.toSet().difference(routes.toSet()),
      isEmpty,
      reason: 'a manifest row for a route the router does not have',
    );
    expect(
      routes.toSet().difference(rows.toSet()),
      isEmpty,
      reason: 'a routed path the manifest does not classify',
    );
  });

  test('every row says enough to be acted on', () {
    for (final row in routeCoverage) {
      switch (row.status) {
        case CoverageStatus.excluded:
          expect(row.category, isNotNull, reason: row.route);
        case CoverageStatus.planned:
          expect(
            row.owner,
            matches(RegExp(r'^#18(81 [ABC]|84)$')),
            reason: row.route,
          );
        case CoverageStatus.recorded:
        case CoverageStatus.recorder:
          expect(row.category ?? row.owner, isNull, reason: row.route);
      }
    }
  });

  test('the indicator reads the manifest', () {
    for (final row in routeCoverage) {
      final path = row.route.replaceAll(RegExp(r':\w+'), 'x1');
      final t = treatRoute(path);
      switch (row.status) {
        case CoverageStatus.excluded:
          expect((t as Protected).category, row.category, reason: row.route);
        case CoverageStatus.planned:
          expect(t, isA<Unrecorded>(), reason: row.route);
        case CoverageStatus.recorded:
          expect(t, isA<Instrumented>(), reason: row.route);
        case CoverageStatus.recorder:
          expect(t, isA<RecorderScreen>(), reason: row.route);
      }
    }
  });

  test('every registered action is called from a seam', () {
    // Each feature declares its own names; the app's list gives every one of
    // them the name the recorder knows it under.
    const declaredIn = [
      'lib/core/observe/task_ids.dart',
      'lib/features/calendar/domain/calendar_tasks.dart',
      'lib/features/events/domain/decision_tasks.dart',
      'lib/features/reservations/domain/booking_tasks.dart',
      'lib/features/task_recorder/domain/registry_ui.dart',
      'lib/features/workspace/domain/workspace_tasks.dart',
    ];
    const list = 'lib/app/recorder_actions.dart';
    final aliases = {
      for (final m in RegExp(
        r'static const (\w+) = (\w+Actions\.\w+);',
      ).allMatches(File(list).readAsStringSync()))
        m.group(2)!: 'RecorderActions.${m.group(1)!}',
    };
    final names = <String, String>{};
    for (final path in declaredIn) {
      for (final c in RegExp(
        r'abstract final class (\w+Actions) \{([^}]*)\}',
      ).allMatches(File(path).readAsStringSync())) {
        for (final m in RegExp(
          r"static const (\w+) = '([^']+)'",
        ).allMatches(c.group(2)!)) {
          names[m.group(2)!] = '${c.group(1)!}.${m.group(1)!}';
        }
      }
    }
    expect(
      names.keys.toSet(),
      recorderRegistry.actions.map((a) => a.id).toSet(),
      reason: 'every action has a constant, and only actions do',
    );
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) =>
              f.path.endsWith('.dart') &&
              f.path != list &&
              !declaredIn.contains(f.path) &&
              // The forms, and the adapters they call (an adapter maps a
              // form's own choice to the action it is).
              (!f.path.contains('/features/task_recorder/') ||
                  f.path.contains('/features/task_recorder/application/') ||
                  // #2142 — the generic layer's capture.
                  f.path.endsWith('/presentation/ui_capture.dart')),
        )
        .map((f) => f.readAsStringSync())
        .join('\n');
    final dead = [
      for (final e in names.entries)
        if (!_notCalledFromForms.containsKey(e.key) &&
            !sources.contains(e.value) &&
            !sources.contains(aliases[e.value]!))
          e.key,
    ];
    expect(dead, isEmpty, reason: 'registered but called from no form');
  });
}
