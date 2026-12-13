// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A project's period includes its first and last day (a month that lacks
// the start's day ends on its own last day), and a resource's reservations
// include those of the places inside it, never a sibling's.
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_dates.dart';
import 'package:deskilo/features/reservations/presentation/place_relationship.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Inclusive project periods and resource ancestry', () {
    final start = DateTime(2026, 12, 12);
    expect(projectEnd(start, 1, ProjectDurationUnit.days) == start, isTrue, reason: 'One inclusive day');
    expect(projectEnd(start, 3, ProjectDurationUnit.weeks) == DateTime(2027), isTrue, reason: 'Three weeks across years');
    expect(projectEnd(DateTime(2028, 1, 31), 1, ProjectDurationUnit.months) == DateTime(2028, 2, 29), isTrue, reason: 'Leap month clamp');
    expect(projectEnd(DateTime(2026, 12), 1, ProjectDurationUnit.months) == DateTime(2026, 12, 31), isTrue, reason: 'Calendar month');
    const parents = {
      'desk': 'studio',
      'seat': 'desk',
      'studio': 'floor',
      'other': 'floor',
      'loop': 'loop',
    };
    expect(relatedPlace(parents, 'seat', 'studio'), isTrue, reason: 'A class blocks its seats');
    expect(relatedPlace(parents, 'floor', 'seat'), isTrue, reason: 'A floor includes reservations of its seats');
    expect(!relatedPlace(parents, 'other', 'desk'), isTrue, reason: 'Sibling offices stay separate');
    expect(!relatedPlace(parents, 'loop', 'studio'), isTrue, reason: 'Invalid hierarchy terminates');
    expect(relatedPlace(parents, null, 'other'), isTrue, reason: 'All resources');
  });
}
