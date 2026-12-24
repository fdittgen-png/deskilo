// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invented shop with a recorder over it: the smallest app that answers
// everything the capture asks. Its pages are those of invented_app.dart.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'invented_app.dart';

/// What the shop calls each thing a person can do anywhere.
const shopActions = CaptureActions(
  openScreen: 'any.open',
  tap: 'any.tap',
  commitField: 'any.fill',
  command: 'any.command',
  openWindow: 'any.window',
  closeWindow: 'any.window-closed',
);

/// The controls of the shop that have a name of their own.
const _named = {'pay', 'gift', 'note', 'mail', 'to-shed', 'tools', 'ask'};

/// What a control without one is called.
const _unnamed = 'no-name';

const _anywhere = 'shop.any';

/// What the shop lets into a recording.
const _registry = ActionRegistry(
  contractVersion: 1,
  surfaces: [RecorderSurface(_anywhere)],
  actions: [
    ActionSpec(
      'any.open',
      surface: _anywhere,
      kind: ActionKind.navigate,
      generic: GenericAction.openScreen,
      targets: {'/store', '/shed'},
      payloadFields: {'label'},
    ),
    ActionSpec(
      'any.tap',
      surface: _anywhere,
      kind: ActionKind.select,
      generic: GenericAction.tap,
      targets: {..._named, _unnamed},
      payloadFields: {'label'},
    ),
    ActionSpec(
      'any.fill',
      surface: _anywhere,
      kind: ActionKind.fieldCommit,
      generic: GenericAction.commitField,
      targets: {..._named, _unnamed},
      payloadFields: {'label'},
    ),
    ActionSpec(
      'any.command',
      surface: _anywhere,
      kind: ActionKind.submit,
      generic: GenericAction.command,
      targets: {'save'},
      outcomes: {'done', 'refused'},
    ),
    ActionSpec(
      'any.window',
      surface: _anywhere,
      kind: ActionKind.navigate,
      generic: GenericAction.openWindow,
    ),
    ActionSpec(
      'any.window-closed',
      surface: _anywhere,
      kind: ActionKind.navigate,
      generic: GenericAction.closeWindow,
    ),
  ],
  outcomes: [
    OutcomeSpec('done', state: ObservationState.confirmed),
    OutcomeSpec('refused', state: ObservationState.refused),
  ],
  prerequisites: [],
  safeFields: {
    'label': SafeField('label', {'w.pay', 'w.gift', 'w.store', 'w.shed'}),
  },
  acceptsPage: _isPage,
  unnamedControl: _unnamed,
);

bool _isPage(String page) => const InventedPages().holds(page);

/// The words of the shop, by the key of each message.
class _ShopWords implements ControlWords {
  const _ShopWords();

  static const _keys = {
    'Pay': 'w.pay',
    'Gift wrap': 'w.gift',
    'Store': 'w.store',
    'Shed': 'w.shed',
  };

  @override
  String? keyOf(String? text) => _keys[text];

  @override
  String? titleOf(Widget title) => title is Text ? title.data : null;
}

/// Keeps nothing: the controller holds the steps a test reads.
class _NoDisk implements RecordingSink, RecordingWriter {
  const _NoDisk();

  @override
  Future<RecordingWriter> begin(RecordingHeader header) async => this;
  @override
  Future<void> segment(RecordingSegment segment) async {}
  @override
  Future<void> step(RecordedStep step) async {}
  @override
  Future<void> end(RecordingEndReason reason, Completeness completeness) async {}
  @override
  Future<void> discard() async {}
}

/// Remembers what the capture could not note.
class HeardLog implements TaskLog {
  /// The messages, in order.
  final List<String> messages = [];

  @override
  void warn(String message, {Object? error, StackTrace? stackTrace}) =>
      messages.add(message);
}

/// Follows a guide: remembers what it was told, in order.
class HeardFollower implements ControlFollower {
  /// Each step and each result, as one word.
  final List<String> heard = [];

  /// Fails at every step while set.
  bool broken = false;

  @override
  void step(String action, {String? target}) {
    if (broken) throw StateError('deaf');
    heard.add(target == null ? action : '$action $target');
  }

  @override
  void Function(String outcome)? attempt(String action, {String? target}) {
    heard.add('$action $target?');
    return (outcome) => heard.add('$action $target $outcome');
  }
}

/// The shop on the screen, with the capture over it.
class CapturedShop {
  /// The shop, whose recorder stands on [initialPage] when it begins.
  CapturedShop({this.initialPage = '/store'});

  /// The page the recorder knows at first; null when nobody told it one.
  final String? initialPage;

  /// The page that is open.
  final page = InventedNavigator().page;

  /// What the recorder keeps.
  late final recorder = RecorderController(
    sink: const _NoDisk(),
    platform: RecordingPlatform.unknown,
    registry: _registry,
    pages: const InventedPages(),
    clock: () => 0,
    dedupeWindowMs: -1,
    initialPage: initialPage,
  );

  /// What went wrong without the shop noticing.
  final log = HeardLog();

  /// The guide that listens; null while there is none.
  HeardFollower? follower;

  /// Whether the page on top is none of the recorder's business.
  bool protected = false;

  /// Whether a gift is wrapped.
  final gift = ValueNotifier(false);

  /// How often the buttons did their work.
  int paid = 0;

  /// The capture under test.
  late final capture = ControlCapture(
    controller: () => recorder,
    follower: () => follower,
    protectedNow: () => protected,
    actions: shopActions,
    names: ControlNames(
      exact: _named,
      patterns: const [],
      unnamed: _unnamed,
      ownPrefixes: const ['recording-indicator'],
    ),
    words: const _ShopWords(),
    log: log,
  );

  /// The steps kept so far.
  List<RecordedStep> get steps => recorder.snapshot?.steps ?? const [];

  /// Starts recording, with what is entered when [values] is set.
  Future<void> record({bool values = false}) => recorder.start(
    scope: const RecorderScope('shop'),
    captureValues: values,
  );

  /// Shows the shop; [over] lies above its pages.
  Future<void> show(
    WidgetTester tester, {
    Widget over = const SizedBox.shrink(),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [WindowObserver(capture.windowChanged)],
        builder: (_, child) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: capture.onPointerDown,
          onPointerUp: capture.onPointerUp,
          onPointerCancel: capture.onPointerCancel,
          child: Stack(
            children: [
              Actions(
                dispatcher: capture.guideListener.dispatcher,
                actions: const <Type, Action<Intent>>{},
                child: child!,
              ),
              over,
            ],
          ),
        ),
        home: ValueListenableBuilder(
          valueListenable: page,
          builder: (_, page, _) => page == '/store' ? _store() : _shed(),
        ),
      ),
    );
    capture.attach();
    addTearDown(capture.detach);
    await tester.pumpAndSettle();
  }

  /// Opens the other page, as a router of the shop would say it.
  void openShed() {
    page.value = '/shed';
    recorder.setPage('/shed');
    capture.screenOpened('/shed');
  }

  /// Something to pay, to switch and to fill in.
  Widget _store() => Scaffold(
    appBar: AppBar(title: const Text('Store')),
    body: Column(
      children: [
        TextButton(
          key: const ValueKey('pay'),
          onPressed: () => paid++,
          child: const Text('Pay'),
        ),
        TextButton(onPressed: () => paid++, child: const Text('for Anna')),
        ValueListenableBuilder(
          valueListenable: gift,
          builder: (_, on, _) => SwitchListTile(
            key: const ValueKey('gift'),
            title: const Text('Gift wrap'),
            value: on,
            onChanged: (next) => gift.value = next,
          ),
        ),
        const TextField(key: ValueKey('note')),
        const TextField(key: ValueKey('mail')),
        const TextField(key: ValueKey('hall-7')),
        Builder(
          builder: (context) => TextButton(
            key: const ValueKey('ask'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const SizedBox.shrink(),
            ),
            child: const Text('?'),
          ),
        ),
      ],
    ),
  );

  /// A page with nothing but the tools.
  Widget _shed() => Scaffold(
    appBar: AppBar(title: const Text('Shed')),
    body: TextButton(
      key: const ValueKey('tools'),
      onPressed: () {},
      child: const Text('tools'),
    ),
  );
}
