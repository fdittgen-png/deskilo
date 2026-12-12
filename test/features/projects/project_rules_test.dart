// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/projects/project_dates.dart';
import 'package:deskilo/features/reservations/presentation/place_relationship.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Inclusive project periods and resource ancestry', () {
    void check(bool valid, String reason) {
      if (!valid) throw StateError(reason);
    }

    final start = DateTime(2026, 12, 12);
    check(projectEnd(start, 1, 'Days') == start, 'One inclusive day');
    check(
      projectEnd(start, 3, 'Weeks') == DateTime(2027, 1, 1),
      'Three weeks across years',
    );
    check(
      projectEnd(DateTime(2028, 1, 31), 1, 'Months') == DateTime(2028, 2, 29),
      'Leap month clamp',
    );
    check(
      projectEnd(DateTime(2026, 12, 1), 1, 'Months') == DateTime(2026, 12, 31),
      'Calendar month',
    );
    const parents = {
      'desk': 'studio',
      'seat': 'desk',
      'studio': 'floor',
      'other': 'floor',
      'loop': 'loop',
    };
    check(relatedPlace(parents, 'seat', 'studio'), 'A class blocks its seats');
    check(
      relatedPlace(parents, 'floor', 'seat'),
      'A floor includes reservations of its seats',
    );
    check(
      !relatedPlace(parents, 'other', 'desk'),
      'Sibling offices stay separate',
    );
    check(
      !relatedPlace(parents, 'loop', 'studio'),
      'Invalid hierarchy terminates',
    );
    check(relatedPlace(parents, null, 'other'), 'All resources');
  });
}
