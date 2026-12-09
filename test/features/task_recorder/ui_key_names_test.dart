// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- how the generic capture names a key, apart from the capture.
import 'package:deskilo/features/task_recorder/presentation/ui_capture/ui_key_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a key fits a pattern', () {
    final perm = 'perm-{}-{}'.split('{}');
    test('something non-empty in each hole', () {
      expect(keyFitsParts(perm, 'perm-admin-member'), isTrue);
    });
    test('an empty hole does not fit', () {
      expect(keyFitsParts(perm, 'perm--member'), isFalse);
      expect(keyFitsParts(perm, 'perm-admin-'), isFalse);
    });
    test('another prefix or suffix does not fit', () {
      expect(keyFitsParts(perm, 'role-admin-member'), isFalse);
      expect(keyFitsParts('{}-row'.split('{}'), 'a-rows'), isFalse);
    });
    test('the middle parts come in order', () {
      final parts = 'a-{}-b-{}-c'.split('{}');
      expect(keyFitsParts(parts, 'a-1-b-2-c'), isTrue);
      expect(keyFitsParts(parts, 'a-1-2-c'), isFalse);
    });
  });

  test("the recorder's own controls are never noted", () {
    for (final key in ['recording-indicator', 'task-recorder-stop', 'task-recording-x', 'task-workbench', 'guide-next']) {
      expect(isRecorderControlKey(key), isTrue, reason: key);
    }
    expect(isRecorderControlKey('booking-confirm'), isFalse);
    expect(isRecorderControlKey(null), isFalse);
  });
}
