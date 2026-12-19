// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An Activity has no system services before onCreate(). A helper built as a
// field of MainActivity runs its own field initializers in the Activity's
// constructor, so an eager getSystemService there crashes the release app at
// launch (the Android boot check, master red of 19 Dec). The Dart suite never
// starts the Activity, so this pin reads the Kotlin sources.

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

void main() {
  test('no Kotlin field reads a system service eagerly', () {
    final eager = RegExp(
      r'^\s*(private\s+|internal\s+)?val\s+\w+(\s*:\s*[\w.?<>]+)?\s*=\s*'
      r'([\w.]+\.)?getSystemService\(',
      multiLine: true,
    );
    final offenders = <String>[
      for (final file in filesWithExtension(
        'android/app/src/main/kotlin',
        '.kt',
        recursive: true,
      ))
        for (final match in eager.allMatches(file.readAsStringSync()))
          '${file.path}: ${match.group(0)!.trim()}',
    ];
    expect(
      offenders,
      isEmpty,
      reason:
          'read the service in onCreate() or later, or use '
          '`by lazy { … }`: an Activity has none before onCreate()',
    );
  });

  test('the pattern catches the crash of 19 Dec', () {
    final eager = RegExp(
      r'^\s*(private\s+|internal\s+)?val\s+\w+(\s*:\s*[\w.?<>]+)?\s*=\s*'
      r'([\w.]+\.)?getSystemService\(',
      multiLine: true,
    );
    expect(
      eager.hasMatch(
        '    private val usb = activity.getSystemService('
        'Context.USB_SERVICE) as UsbManager',
      ),
      isTrue,
    );
    expect(
      eager.hasMatch(
        '    private val usb by lazy { activity.getSystemService('
        'Context.USB_SERVICE) as UsbManager }',
      ),
      isFalse,
    );
  });
}
