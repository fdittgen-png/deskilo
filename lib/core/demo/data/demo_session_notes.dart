// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- the Demo's session notes: the class under way on today's roster carries a logistical note its
// practitioner wrote before it began, in the visitor's language; the rest have none until someone writes one. The
// sessions' in-memory notes start from them (demo_sessions.dart).
import '../demo_names.dart';
import '../seed/demo_session_facts.dart' show demoRosterUnderWay;

/// The session of the Demo's roster that carries a note: the class under way.
const String _noted = 'demo-roster-session-yoga';

/// The Demo's notes on the day of [now], by session id, each made by [make].
Map<String, T> demoSessionNotes<T>(
  DateTime now,
  T Function({
    required String sessionId,
    String? text,
    String? writtenBy,
    DateTime? writtenAt,
  })
  make,
) => {
  _noted: make(
    sessionId: _noted,
    text: DemoNames.of(DemoName.sessionNote),
    writtenBy: 'Inès Morel',
    writtenAt: now.subtract(demoRosterUnderWay * 2),
  ),
};
