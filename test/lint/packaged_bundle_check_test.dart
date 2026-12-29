// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every job that builds an app and hands it on checks first that the finished package carries the file that sets up a
// server, made from the sources of that build. A new job that publishes finds itself named here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _check = 'dart run tool/check_packaged_bundle.dart';

/// The workflows that build an app nobody installs, each with the reason.
const _notPublished = {
  'android-boot.yml': 'starts the app on an emulator; what it uploads is the log of that start',
  'browser-walk.yml': 'walks through a build made for the walk; its artifact lives one day',
};

/// The text of a file with its comment lines left out.
String _code(File file) => file.readAsLinesSync().where((l) => !l.trimLeft().startsWith('#')).join('\n');

/// What is missing in [text], a workflow that builds an app; null when the check stands between the last build and the
/// first upload after it.
String? _gap(String text) {
  final built = text.lastIndexOf(RegExp('flutter build (apk|appbundle|web|macos|windows|linux|ios|ipa)'));
  final check = text.indexOf(_check, built);
  if (check < 0) return 'has no "$_check <package>" after its build';
  final upload = RegExp('uses: actions/upload-(pages-)?artifact|gh release (create|upload)').firstMatch(text.substring(built));
  if (upload != null && built + upload.start < check) return 'uploads before it checks';
  return null;
}

void main() {
  final builders = {
    for (final file in filesWithExtension('.github/workflows', '.yml'))
      if (RegExp('flutter build (apk|appbundle|web|macos|windows|linux|ios|ipa)').hasMatch(_code(file)))
        file.uri.pathSegments.last: _code(file),
  };

  test('every workflow that builds an app checks the package before it uploads it', () {
    expect(builders.keys, containsAll(['web.yml', 'play-internal.yml', 'macos-app.yml', 'windows-msi.yml']));
    expect([
      for (final MapEntry(key: name, value: text) in builders.entries)
        if (!_notPublished.containsKey(name))
          if (_gap(text) case final gap?) '$name $gap',
    ], isEmpty);
    expect(builders.keys, containsAll(_notPublished.keys), reason: 'an exception for a workflow that builds no app');
    expect(File('tool/check_packaged_bundle.dart').existsSync(), isTrue, reason: 'the steps pass when it is not there');
  });

  test('the app for iOS is checked in the lane that builds it', () {
    final lane = _code(File('ios/fastlane/Fastfile')).split('lane :build_appstore do').last.split('\n  end\n').first;
    expect(lane.indexOf(_check), greaterThan(lane.indexOf('build_app(')));
  });

  test('a missing check and a late one are both found', () {
    const build = 'run: flutter build web\n';
    const upload = 'uses: actions/upload-artifact@v7\n';
    expect(_gap('$build$upload'), contains('has no'));
    expect(_gap('$build$upload$_check build/web'), contains('uploads before'));
    expect(_gap('$build$_check build/web\n$upload'), isNull);
  });
}
