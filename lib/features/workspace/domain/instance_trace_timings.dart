// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T3 -- where the forms' time goes, as the installation's operator reads it (`instance_trace_timings_v1`, 1127):
// per form, how often it was opened and how long it took to show; the longest tasks; and for one form, the parts it
// waited for and its longest spans. What the apps sent, cleaned twice, nothing more.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/trace/timings/timing_recorder.dart' show TimingKind;

export '../../../core/trace/timings/timing_recorder.dart' show TimingKind;

/// One form of the window: how often it was opened and how long it took to show (half the openings faster than
/// [p50Ms], nineteen in twenty faster than [p95Ms]).
typedef FormTiming = ({String route, int opened, int p50Ms, int p95Ms});

/// A part a form waited for: a provider, a server call, a task or a slow frame, by its name.
typedef TimingPart = ({
  String route,
  TimingKind kind,
  String label,
  int count,
  int totalMs,
  int p95Ms,
  int maxMs,
});

/// One of a form's longest spans.
typedef TimingSpanRead = ({
  TimingKind kind,
  String label,
  int startedMs,
  int durationMs,
  DateTime reportedAt,
});

/// Every form of the window, the slowest first, and the longest tasks.
class TimingOverview {
  const TimingOverview({required this.forms, required this.longestTasks});

  factory TimingOverview.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'instance_trace_timings_v1');
    return TimingOverview(
      forms: [
        for (final f in _rows(r, 'forms'))
          (
            route: f.string('route'),
            opened: f.integer('opened'),
            p50Ms: f.integer('p50_ms'),
            p95Ms: f.integer('p95_ms'),
          ),
      ],
      longestTasks: [for (final t in _rows(r, 'longest_tasks')) _part(t)],
    );
  }

  static const empty = TimingOverview(forms: [], longestTasks: []);

  final List<FormTiming> forms;
  final List<TimingPart> longestTasks;
}

/// One form: where its time went, part by part (the most time first), and its longest spans.
class FormBreakdown {
  const FormBreakdown({
    required this.route,
    required this.parts,
    required this.longest,
  });

  factory FormBreakdown.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'instance_trace_timings_v1');
    final route = r.string('route');
    return FormBreakdown(
      route: route,
      parts: [for (final p in _rows(r, 'parts')) _part(p, route: route)],
      longest: [
        for (final s in _rows(r, 'longest'))
          (
            kind: TimingKind.of(s.string('kind')),
            label: s.stringOr('label'),
            startedMs: s.integer('started_ms'),
            durationMs: s.integer('duration_ms'),
            reportedAt: s.dateTime('reported_at'),
          ),
      ],
    );
  }

  final String route;
  final List<TimingPart> parts;
  final List<TimingSpanRead> longest;
}

TimingPart _part(JsonReader p, {String? route}) => (
  route: route ?? p.stringOr('route'),
  kind: TimingKind.of(p.string('kind')),
  label: p.stringOr('label'),
  count: p.integer('count'),
  totalMs: p.intOrNull('total_ms') ?? 0,
  p95Ms: p.integer('p95_ms'),
  maxMs: p.integer('max_ms'),
);

/// The rows of [r]'s list [key], each read as an object.
List<JsonReader> _rows(JsonReader r, String key) => [
  for (final o in r.list(key))
    JsonReader.of(o, context: 'instance_trace_timings_v1.$key'),
];
