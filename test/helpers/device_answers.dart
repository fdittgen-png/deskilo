// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A test of the whole app runs the app's own composition, so it asks the device: for the settings it keeps, for a folder, to
// set the title of its window. The test process has no device, and there a question stays open for good: whatever waits for
// the answer, and with it the whole app of that test, stays in memory until the last test of the process has ended.
import 'package:deskilo/core/privacy/switcher_cover.dart';
import 'package:flutter/foundation.dart' show BindingBase;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _folders = 'plugins.flutter.io/path_provider';

/// What each of these channels answers with: nothing, or an empty list of actions, in its own encoding.
final Map<String, ByteData?> _nothing = {
  SystemChannels.platform.name: SystemChannels.platform.codec.encodeSuccessEnvelope(null),
  for (final name in const [SwitcherCover.channelName, _folders])
    name: const StandardMethodCodec().encodeSuccessEnvelope(null),
  // every field for text asks which actions the device offers on a text
  SystemChannels.processText.name: SystemChannels.processText.codec.encodeSuccessEnvelope(const <Object?, Object?>{}),
};

/// Answers for a device that has kept no setting, has no folder and no action on a text to offer, and takes every title and
/// cover; a channel a test answers itself stays with that test. To be taken back with [noDeviceAnswers].
void answerForTheDevice() {
  SharedPreferences.setMockInitialValues(const {});
  _answerQuestions();
}

/// The same answers for a test that does not think of the device: flutter_test_config.dart calls it before each test, so none
/// finds the settings another one has kept. A test without widgets gets no device: that would take the real clock and the
/// network from it.
void answerForTheDeviceOfAnyTest() {
  SharedPreferences.setMockInitialValues(const {});
  if (BindingBase.debugBindingType() != null) _answerQuestions();
}

/// For a test that draws a map: told that there is no folder for its pictures, the map fails the test, so that one question
/// stays open. Only for those, because an open question keeps the app of its test in memory.
void leaveTheFolderQuestionOpen() => _answerQuestions(except: _folders);

void _answerQuestions({String? except}) {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  messenger.allMessagesHandler = (channel, handler, message) {
    if (handler != null) return handler(message);
    if (channel != except && _nothing.containsKey(channel)) return Future.value(_nothing[channel]);
    return messenger.delegate.send(channel, message);
  };
}

/// Leaves the questions of the next test to the test process again.
void noDeviceAnswers() => TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.allMessagesHandler = null;
