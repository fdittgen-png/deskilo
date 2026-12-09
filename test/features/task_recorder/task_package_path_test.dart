// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the task package's path rule, apart from the reader: only the allow-list is read.
import 'package:deskilo/features/task_recorder/package/task_package_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the allow-list is read', () {
    for (final name in ['manifest.json', 'recording.json', 'transcript.md', 'storyboard.json', 'media/step-1.png']) {
      expect(taskPackagePathIssue(name), isNull, reason: name);
    }
  });

  test('a traversal, an absolute or drive path, a backslash or a control character is unsafe', () {
    for (final name in ['../x.json', '/etc/passwd', 'c:/x', r'media\a.png', 'media//a.png', 'a/./b', '', 'a\u0001b']) {
      expect(taskPackagePathIssue(name), TaskPackageIssueCode.unsafePath, reason: name);
    }
  });

  test('anything else outside the list is unexpected: upper case, another type, a nested archive', () {
    for (final name in ['media/A.png', 'media/a.exe', 'media/a.zip', 'extra.json', 'media/sub/a.png']) {
      expect(taskPackagePathIssue(name), TaskPackageIssueCode.unexpectedEntry, reason: name);
    }
  });
}
