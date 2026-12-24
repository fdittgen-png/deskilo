// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The answer of my_business_capacities_v1 as the app reads it: days without an hour, words it does not know kept as
// unknown, and an answer of another shape an error, never an empty list.
import 'package:deskilo/features/me/domain/business_capacities.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _business({Object? capacities, Object? parts}) => {
  'workspace_id': 'ws-1',
  'name': 'Atelier',
  'test_side': false,
  'capacities':
      capacities ??
      [
        {'kind': 'member', 'state': 'holds', 'since': '2025-01-31', 'until': null},
      ],
  'parts': parts ?? ['identity', 'presence'],
};

void main() {
  test('every business with its capacities, days and parts', () {
    final b = knowingBusinessesOf({
      'businesses': [_business()],
    }).single;
    expect(b.name, 'Atelier');
    expect(b.testSide, isFalse);
    expect(b.parts, [VisibilityField.identity, VisibilityField.presence]);
    final c = b.capacities.single;
    expect(c.kind, BusinessCapacityKind.member);
    expect(c.state, BusinessCapacityState.holds);
    expect(c.since, DateTime(2025, 1, 31));
    expect(c.until, isNull);
  });

  test('every word the server may answer has its kind and its state', () {
    for (final kind in BusinessCapacityKind.values) {
      expect(BusinessCapacityKind.of(kind.wire), kind);
    }
    for (final state in BusinessCapacityState.values) {
      expect(BusinessCapacityState.of(state.wire), state);
    }
    expect(BusinessCapacityKind.of('tenant'), BusinessCapacityKind.unknown);
    expect(BusinessCapacityState.of('resting'), BusinessCapacityState.unknown);
  });

  test('a part without a name here is kept, not dropped', () {
    final b = knowingBusinessesOf({
      'businesses': [
        _business(parts: ['future_part']),
      ],
    }).single;
    expect(b.parts, [null]);
  });

  test('an answer of another shape is an error', () {
    for (final raw in <Object?>[
      null,
      const <Object?>[],
      const <String, Object?>{},
      {
        'businesses': [_business(capacities: 'none')],
      },
    ]) {
      expect(() => knowingBusinessesOf(raw), throwsA(isA<JsonShapeException>()), reason: '$raw');
    }
  });
}
