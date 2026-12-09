// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- how the generic capture names a key, apart from the capture.
import 'package:deskilo/features/task_recorder/domain/registry_ui.dart' show uiUnkeyed;
import 'package:deskilo/features/task_recorder/presentation/ui_capture/ui_key_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a key is named by the vocabulary', () {
    test('a listed key by itself', () {
      expect(nameOfUiKey('booking-confirm'), 'booking-confirm');
    });
    test('a key that fits a pattern by the pattern, with something in each hole', () {
      expect(nameOfUiKey('perm-admin-member-0042'), 'perm-{}-{}');
    });
    test('anything else, and no key, is a gap', () {
      expect(nameOfUiKey('typed by somebody'), uiUnkeyed);
      expect(nameOfUiKey('perm-'), uiUnkeyed);
      expect(nameOfUiKey(null), uiUnkeyed);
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
