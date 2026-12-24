// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app's one observer: any number of listeners hear the same thing, one
// that fails disturbs nobody, a result reaches only who heard the attempt and
// still listens, and without a listener a report does nothing.
import 'package:deskilo/core/observe/task_observer.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:flutter_test/flutter_test.dart';

/// Writes down everything it hears; its token is its own.
class _Ear with TaskListener {
  _Ear({this.follows = false});
  final bool follows;
  final heard = <String>[];

  @override
  bool get followsControls => follows;

  @override
  void step(TaskStep step) => heard.add('step ${step.action}');

  @override
  Object? attempt(TaskStep step) {
    heard.add('attempt ${step.action}');
    return this;
  }

  @override
  void result(Object token, String outcome, {Map<String, Object?> payload = const {}}) {
    expect(token, same(this), reason: 'each listener gets its own token back');
    heard.add('result $outcome');
  }

  @override
  Object? started(String domain, String message) {
    heard.add('started $message');
    return this;
  }

  @override
  void ended(Object token, {Object? error, bool pending = false}) {
    expect(token, same(this));
    heard.add('ended ${error ?? 'well'}');
  }

  @override
  void windowChanged({required bool opened}) => heard.add('window $opened');
}

/// Fails at everything it is told.
class _Broken with TaskListener {
  @override
  void step(TaskStep step) => throw StateError('step');

  @override
  Object? attempt(TaskStep step) => throw StateError('attempt');

  @override
  Object? started(String domain, String message) => 'token';

  @override
  void ended(Object token, {Object? error, bool pending = false}) =>
      throw StateError('ended');
}

/// Runs a guarded save named `save` whose action is [action].
Future<String?> _save(Future<void> Function() action) => guardSave(
  domain: 'test',
  message: 'save',
  action: action,
  problem: (_) => 'not saved',
);

void main() {
  late TraceLogger logger;
  setUp(() => logger = TraceLogger.instance = TraceLogger());

  /// Lets [listener] hear until the test is over, or the answer is called.
  void Function() listen(TaskListener listener) {
    final stop = taskObserver.listen(listener);
    addTearDown(stop);
    return stop;
  }

  test('two listeners hear the same command, its start before the action', () async {
    final a = _Ear(), b = _Ear();
    listen(a);
    listen(b);
    expect(await _save(() async => a.heard.add('action')), isNull);
    expect(a.heard, ['started save', 'action', 'ended well']);
    expect(b.heard, ['started save', 'ended well']);

    taskObserver.attempt('do')!.resolve('done');
    taskObserver
      ..step('look')
      ..windowChanged(opened: true);
    expect(a.heard.skip(3), ['attempt do', 'result done', 'step look', 'window true']);
    expect(b.heard.skip(2), a.heard.skip(3));
  });

  test('a listener that throws is logged and disturbs neither the action nor the others', () async {
    listen(_Broken());
    final other = _Ear();
    listen(other);
    var ran = false;
    expect(await _save(() async => ran = true), isNull);
    expect(ran, isTrue);
    taskObserver.step('look');
    taskObserver.attempt('do')!.resolve('done');
    expect(other.heard, ['started save', 'ended well', 'step look', 'attempt do', 'result done']);
    expect(logger.entries.where((e) => e.area == 'observe'), hasLength(3));
  });

  test('a listener removed in the middle of a command hears no result', () async {
    final gone = _Ear(), stays = _Ear();
    final stop = listen(gone);
    listen(stays);
    final attempt = taskObserver.attempt('do')!;
    await _save(() async => stop());
    attempt.resolve('done');
    expect(gone.heard, ['attempt do', 'started save']);
    expect(stays.heard, ['attempt do', 'started save', 'ended well', 'result done']);
  });

  test('a listener that comes later hears no result, not even the same one added again', () {
    final early = _Ear(), late = _Ear();
    final stop = listen(early);
    final attempt = taskObserver.attempt('do')!;
    stop();
    listen(early);
    listen(late);
    attempt.resolve('done');
    expect(early.heard, ['attempt do']);
    expect(late.heard, isEmpty);
  });

  test('only who follows each control is told of controls, while they listen', () {
    final screens = _Ear(), guide = _Ear(follows: true);
    listen(screens);
    expect(taskObserver.followers, isNull);
    final stop = listen(guide);
    final followers = taskObserver.followers!..step('tap');
    stop();
    followers.step('tap');
    expect(guide.heard, ['step tap']);
    expect(screens.heard, isEmpty);
  });

  test('without a listener nothing is done and nothing is created', () async {
    expect(taskObserver.attempt('do'), isNull);
    expect(taskObserver.started('test', 'save'), isNull);
    expect(taskObserver.followers, isNull);
    expect(taskObserver.holdsUnsavedText, isFalse);
    taskObserver
      ..step('look')
      ..windowChanged(opened: true);
    expect(await _save(() async {}), isNull);
    expect(await _save(() async => throw StateError('no')), 'not saved');
  });
}
