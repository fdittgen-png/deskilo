// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The doctor's findings as a whole: whether they need a person, and the report the command line prints.
import '../diagnostics/doctor_english.dart';
import 'doctor_finding.dart';

/// True when anything the doctor found needs a human.
bool hasProblem(List<DoctorFinding> findings) =>
    findings.any((f) => f.isProblem);

/// #1308 — an alarm blocks; a warning is shown and does not.
bool hasAlarm(List<DoctorFinding> findings) =>
    findings.any((f) => f.level == DoctorLevel.alarm);

/// The findings as a report — the same text on a terminal and in an issue.
///
/// #1313 — [redacted] is for a run whose log is PUBLIC: the scheduled
/// workflow lives in a public repository, so it publishes each finding's
/// level, title and count, never an object name, a policy definition or a
/// row. The names are for `tool/instance.dart doctor` run by an operator.
String doctorReport(
  String ref,
  List<DoctorFinding> findings, {
  bool redacted = false,
}) {
  final buffer = StringBuffer('instance doctor — $ref\n\n');
  for (final finding in findings) {
    buffer.writeln(redacted
        ? '${switch (finding.level) {
            DoctorLevel.ok => 'ok   ',
            DoctorLevel.warn => 'warn ',
            DoctorLevel.alarm => 'ALARM',
          }}  ${finding.title}'
            '${finding.count == null ? '' : ' (${finding.count})'}'
        : '$finding');
  }
  final problems = findings.where((f) => f.isProblem).length;
  buffer
    ..writeln()
    ..writeln(problems == 0
      ? doctorHealthyEnglish
      : doctorNeedsHumanEnglish(problems));
  return buffer.toString();
}
