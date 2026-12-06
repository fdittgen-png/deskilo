// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- the reason of a refused roster command (DKO14) is decoded from a JSON text or a map; an unknown reason, an
// empty detail or a detail of another shape names the generic refusal and never throws.
import 'package:deskilo/features/sessions/domain/session_roster_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every reason the server writes is decoded from its JSON text', () {
    for (final r in SessionRosterRefusal.values.where(
      (r) => r != SessionRosterRefusal.refused,
    )) {
      expect(
        SessionRosterRefusal.ofDetails('{"reason": "${r.wire}"}'),
        r,
        reason: r.wire,
      );
    }
  });

  test(
    'a map, a compact text and a detail with more keys name the same reason',
    () {
      expect(
        SessionRosterRefusal.ofDetails({'reason': 'too_early'}),
        SessionRosterRefusal.tooEarly,
      );
      expect(
        SessionRosterRefusal.ofDetails('{"reason":"closed"}'),
        SessionRosterRefusal.closed,
      );
      expect(
        SessionRosterRefusal.ofDetails(
          '{"reason": "not_booked", "state": "cancelled"}',
        ),
        SessionRosterRefusal.notBooked,
      );
    },
  );

  test(
    'an unknown reason, no detail and another shape are the generic refusal',
    () {
      expect(
        SessionRosterRefusal.ofDetails('{"reason": "moon"}'),
        SessionRosterRefusal.refused,
      );
      expect(
        SessionRosterRefusal.ofDetails(null),
        SessionRosterRefusal.refused,
      );
      expect(
        SessionRosterRefusal.ofDetails('plain text'),
        SessionRosterRefusal.refused,
      );
      expect(SessionRosterRefusal.ofDetails(42), SessionRosterRefusal.refused);
      expect(SessionRosterRefusal.of(''), SessionRosterRefusal.refused);
    },
  );
}
