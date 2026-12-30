// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refused of a member's time, read from the keys of its refusal.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/member_time.dart';
import 'project_refusal.dart';

/// Whether [error] refused to change a time because it waits for a decision.
bool memberTimeWaits(Object error) => _ofTheTime(error, 'not_ready');

/// Whether [error] refused to change a time because it was decided: accepted, or decided a moment ago.
bool memberTimeDecided(Object error) => _ofTheTime(error, 'posted') || serverErrorCode(error) == DkCode.dkd01;

/// Whether [error] says that the team has no rate for the member yet: only a server of before refuses time for it.
bool memberTimeWithoutRate(Object error) => switch (projectRefusalOf(error)) {
  (field: RefusedField.team, reason: 'no_rate', digits: _, entries: _) => true,
  _ => false,
};

/// Whether [error] refused the person: they are not on the team any more, or may not record time.
bool memberTimeNotTheirs(Object error) => serverErrorCode(error) == DkCode.dkn01;

/// What [error] says is wrong with which field of the form; null when it names none.
(MemberTimeField, MemberTimeProblem)? memberTimeRefused(Object error) {
  final refusal = projectRefusalOf(error);
  final problem = refusal == null ? null : MemberTimeProblem.of(refusal.reason);
  final field = switch (refusal?.field) {
    RefusedField.project => MemberTimeField.project,
    RefusedField.day => MemberTimeField.day,
    RefusedField.atTime => MemberTimeField.atTime,
    RefusedField.minutes => MemberTimeField.minutes,
    RefusedField.label => MemberTimeField.label,
    _ => null,
  };
  return field == null || problem == null ? null : (field, problem);
}

/// Whether [error] refused what was asked of the time itself for [reason].
bool _ofTheTime(Object error, String reason) => switch (projectRefusalOf(error)) {
  (field: RefusedField.id, reason: final said, digits: _, entries: _) => said == reason,
  _ => false,
};
