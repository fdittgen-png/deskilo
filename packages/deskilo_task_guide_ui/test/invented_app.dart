// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A shop of two pages with the guide's layer over it: the smallest app that
// answers everything the layer asks.

import 'dart:async';

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'invented_words.dart';

const _pay = 'shop.pay';
const _fetch = 'shop.fetch';

const _shop = ActionRegistry(
  contractVersion: 1,
  surfaces: [
    RecorderSurface('shop.store', page: '/store'),
    RecorderSurface('shop.shed', page: '/shed'),
  ],
  actions: [
    ActionSpec(
      _pay,
      surface: 'shop.store',
      kind: ActionKind.select,
      control: 'pay',
    ),
    ActionSpec(
      _fetch,
      surface: 'shop.shed',
      kind: ActionKind.select,
      control: 'tools',
    ),
  ],
  outcomes: [],
  prerequisites: [],
  safeFields: {},
  acceptsPage: _isPage,
);

bool _isPage(String page) =>
    const {'/store', '/shed', '/parcel/:id'}.contains(page);

/// To pay in the store.
const payStep = GuideStep(
  id: 'pay',
  kind: GuideStepKind.perform,
  action: _pay,
  destination: '/store',
);

/// To fetch the tools from the shed.
const fetchStep = GuideStep(
  id: 'fetch',
  kind: GuideStepKind.perform,
  action: _fetch,
  destination: '/shed',
);

/// To read one parcel, which only the reader can choose.
const parcelStep = GuideStep(
  id: 'parcel',
  kind: GuideStepKind.instruction,
  text: 'x',
  destination: '/parcel/:id',
);

/// The pages of the shop; a parcel is chosen in the store.
class InventedPages implements PageCatalogue {
  /// The one catalogue of the shop.
  const InventedPages();

  @override
  bool holds(String page) => _isPage(page);

  @override
  String? pageOf(String? pattern) =>
      pattern != null && holds(pattern) ? pattern : null;

  @override
  String? pageOpened(String? target, Map<String, String> payload) =>
      pageOf(target);

  @override
  String? pageOfSurface(String? id) => _shop.surface(id)?.page;

  @override
  String? pageOfAction(String? id) => pageOfSurface(_shop.action(id)?.surface);

  @override
  String? entryOf(String page) => page == '/parcel/:id' ? '/store' : page;
}

/// A session without rules: it does what it is asked and says so.
class InventedSession implements GuideCommands {
  /// What the layer listens to.
  final ValueNotifier<GuideSessionState> state = ValueNotifier(
    const GuideSessionState(),
  );

  /// The pages the layer said were opened for a step.
  final List<(String, String)> openings = [];

  GuideRun get _run => state.value.run!;

  /// Opens a guide of [steps].
  void start(List<GuideStep> steps) => _say(
    run: GuideRun(
      TaskGuide(actionContractVersion: 1, title: 'Shop', steps: steps),
      registry: _shop,
    ),
  );

  /// Pauses the guide for [reason]; [elsewhere] is where the person went.
  void pause(GuidePauseReason reason, {String? elsewhere}) {
    _run.pause();
    _say(run: _run, reason: reason, elsewhere: elsewhere);
  }

  /// Something happened that is no part of the guide: nothing is said of it.
  void unheard() => _run.onAction('shop.other');

  /// Tells the layer where the guide is now.
  void _say({GuideRun? run, GuidePauseReason? reason, String? elsewhere}) =>
      state.value = GuideSessionState(
        run: run,
        pauseReason: reason,
        elsewhere: elsewhere,
        revision: state.value.revision + 1,
      );

  /// Does [apply] to the run and says so.
  void _change(void Function(GuideRun run) apply) {
    apply(_run);
    _say(run: _run);
  }

  @override
  void visit(String id) => _change((run) => run.visit(id));
  @override
  void acknowledge() => _change((run) => run.acknowledge());
  @override
  void skip() => _change((run) => run.skip());
  @override
  void back() => _change((run) => run.back());
  @override
  void stop() => _change((run) => run.stop());
  @override
  bool resume() {
    _change((run) => run.resume());
    return true;
  }

  @override
  void close() => _say();
  @override
  void opened(GuideStep step, {required String page}) =>
      openings.add((step.id, page));
}

/// Two pages and the question that stands before typed work is lost.
class InventedNavigator implements GuideNavigator {
  /// The page that is open.
  final ValueNotifier<String> page = ValueNotifier('/store');

  /// Something is typed on the page and not saved.
  bool typed = false;

  /// The reader's answer to the question whether to leave; null while there
  /// is no question.
  Completer<bool>? question;

  /// Whether the reader saw the control already, for each page asked for.
  final List<bool> atControl = [];

  @override
  Listenable get changes => page;
  @override
  bool shows(String page) => this.page.value == page;
  @override
  bool isOpen(String page) => this.page.value == page;
  @override
  bool lacksRecord(String page) => page == '/parcel/:id';
  @override
  bool get holdsInput => typed;

  @override
  Future<bool> open(
    String page, {
    required bool ask,
    required bool atControl,
  }) async {
    this.atControl.add(atControl);
    if (ask && !await (question = Completer<bool>()).future) return false;
    this.page.value = page == '/parcel/:id' ? '/store' : page;
    return true;
  }
}

/// The shop on the screen, with the layer over it.
class InventedShop {
  /// What the guide is asked, and what it says.
  final session = InventedSession();

  /// The two pages.
  final navigator = InventedNavigator();

  /// Whether another help speaks.
  final blocked = ValueNotifier(false);

  /// The scrolling of the store.
  final scroll = ScrollController();

  final _names = ControlNames(
    exact: {'pay', 'tools'},
    patterns: [],
    unnamed: 'no-name',
  );

  /// Shows the shop; [below] lies on the page beside its controls, and
  /// without [pages] the app has no navigator to offer.
  Future<void> show(
    WidgetTester tester, {
    Widget below = const SizedBox.shrink(),
    bool pages = true,
  }) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Stack(
          children: [
            child!,
            Positioned.fill(
              child: ValueListenableBuilder(
                valueListenable: blocked,
                builder: (_, blocked, _) => GuideHost(
                  session: session.state,
                  commands: session,
                  navigator: pages ? navigator : null,
                  pages: const InventedPages(),
                  names: _names,
                  words: (_) => const InventedWords(),
                  blocked: blocked,
                  motion: true,
                ),
              ),
            ),
          ],
        ),
        home: Scaffold(
          body: Stack(
            children: [
              ValueListenableBuilder(
                valueListenable: navigator.page,
                builder: (_, page, _) => page == '/store' ? _store() : _shed(),
              ),
              below,
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A long page with the button to pay on it.
  Widget _store() => ListView(
    controller: scroll,
    children: [
      const SizedBox(height: 400),
      TextButton(
        key: const ValueKey('pay'),
        onPressed: () {},
        child: const Text('pay'),
      ),
      const SizedBox(height: 3000),
    ],
  );

  /// A page with nothing but the tools.
  Widget _shed() => Align(
    alignment: Alignment.topRight,
    child: TextButton(
      key: const ValueKey('tools'),
      onPressed: () {},
      child: const Text('tools'),
    ),
  );

  /// Closes the guide and the shop, so that no timer outlives the test.
  Future<void> end(WidgetTester tester) async {
    session.close();
    await tester.pumpWidget(const SizedBox());
  }
}
