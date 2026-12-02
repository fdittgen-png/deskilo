// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- a recording's category values and changed fields are decoded once
// into names; every value the payload vocabulary allows is one of them or is
// knowingly left without words.
import 'package:deskilo/features/task_recorder/domain/recorder_value.dart';
import 'package:deskilo/features/task_recorder/domain/safe_payload.dart';
import 'package:flutter_test/flutter_test.dart';

/// Allowed values the reader is not shown in words (they read as withheld).
const _unworded = {'yes', 'no', 'home', 'discover', 'messages', 'me'};

void main() {
  test('every value and field reads back by its stored name', () {
    for (final v in RecorderValue.values) {
      expect(RecorderValue.fromWire(v.wire), v);
    }
    for (final f in RecorderField.values) {
      if (f == RecorderField.unknown) continue;
      expect(RecorderField.fromWire(f.wire), f);
    }
  });

  test('a value or field from a newer build reads as withheld', () {
    expect(RecorderValue.fromWire('fortnight_future'), RecorderValue.withheld);
    expect(RecorderValue.fromWire(null), RecorderValue.withheld);
    expect(RecorderField.fromWire('parking_future'), RecorderField.unknown);
  });

  test('every value the payload vocabulary allows has a name or is knowingly unworded', () {
    for (final field in safeFields.values) {
      if (field.soft) continue;
      for (final value in field.values) {
        final named = RecorderValue.fromWire(value) != RecorderValue.withheld;
        expect(named || _unworded.contains(value), isTrue, reason: '${field.key}: $value');
        expect(named && _unworded.contains(value), isFalse, reason: '${field.key}: $value');
      }
    }
  });
}
