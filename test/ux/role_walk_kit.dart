// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kit the role walks share. A walk opens one surface (a sheet, a task, a dialog, a picker) the way a person does: the
// Demo app is started as that person, the page is opened, and the controls on it are tapped. The kit then proves which
// launch site of the surface manifest opened it, checks what it shows against the Demo's own data, checks that its last
// action can be reached and pressed, leaves it, and proves that nothing was written. Each role has a test file with its
// table of walks; test/ux/role_walk_coverage_test.dart holds the tables against the manifest.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/desk_frame.dart' show deskModalObserverProvider;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/demo_journey.dart';
import 'experience_guards.dart';
import 'role_walk_rows.dart';

export 'role_walk_rows.dart' show amount, grouped, typed;

/// The windows every walk runs in: a small and a common phone, a tablet held upright, a laptop and a wide screen.
const walkSizes = [Size(320, 568), Size(390, 844), Size(768, 1024), Size(1366, 768), Size(1920, 1080)];

/// The sizes of a surface that only the desk layout offers.
const deskSizes = [Size(1366, 768), Size(1920, 1080)];

/// The one window of a write that starts from the desk's own controls.
const laptopOnly = [Size(1366, 768)];

/// How a size is written in a test name and in the coverage record.
String sizeName(Size s) => '${s.width.toInt()}x${s.height.toInt()}';

/// Who walks: a Demo person in one of the Demo's businesses, signed in or not.
typedef Walker = ({DemoPersona persona, String space, bool signedIn});

/// One surface a role opens, what it must show there and how it is left.
///
/// A control is named by its key. Several keys separated by `|` name the same control in different layouts (a table row
/// on the desk is a card on a phone); the first one on screen is used. `text:` names a control by its words, for the
/// platform's own pickers, which have no keys, and a leading `?` one that only some layouts need,
/// and `row>control` one inside the row of that key.
class SurfaceWalk {
  /// A walk of the manifest row [row], opened from [page] by [taps].
  const SurfaceWalk(
    this.name, {
    required this.row,
    required this.page,
    required this.taps,
    required this.facts,
    required this.last,
    required this.leave,
    this.type = const {},
    this.store,
    this.sizes = walkSizes,
    this.sizesReason,
    this.missing,
  });

  /// What the test is called, after the role.
  final String name;

  /// The key of the launch site in test/fixtures/surface_manifest.json.
  final String row;

  /// The page the walk starts on.
  final String page;

  /// The controls tapped in order; the last tap opens the surface.
  final List<String> taps;

  /// What the surface must show, read from the running session: words, `line:` and
  /// words that stand alone (a number any longer text could hold by chance), or `key:` and the key of a control.
  final Future<List<String>> Function(RoleApp app) facts;

  /// The last action of the surface: it must be reachable and nothing may cover it.
  final String last;

  /// The control that leaves the surface without saving.
  final String leave;

  /// What is typed before leaving, by field: a draft thrown away proves more than an untouched form.
  final Map<String, String> type;

  /// The records this surface could write, as text; compared before and after.
  final Future<List<String>> Function(RoleApp app)? store;

  /// The sizes at which the page offers this surface.
  final List<Size> sizes;

  /// Why [sizes] is not every size.
  final String? sizesReason;

  /// What the surface should show and does not, in plain words: kept in the coverage record until the page says it.
  final String? missing;
}

/// One write a role makes: saved once, then opened again from another place.
class SurfaceWrite {
  /// A write made on [page] through [open] and read back on [secondPage] through [reopen].
  const SurfaceWrite(
    this.name, {
    required this.page,
    required this.open,
    required this.save,
    required this.store,
    required this.listed,
    required this.secondPage,
    required this.reopen,
    required this.detail,
    this.type = const {},
    this.added = 1,
    this.sizes = const [Size(390, 844), Size(1366, 768)],
  });

  /// What the test is called, after the role.
  final String name;

  /// The page and the controls that open the form.
  final String page;
  final List<String> open;

  /// What is typed, and the control that saves it.
  final Map<String, String> type;
  final String save;

  /// The records of this kind, one text each, starting with the record's id.
  final Future<List<String>> Function(RoleApp app) store;

  /// How many records the save adds: none when it changes one.
  final int added;

  /// The windows it is made in.
  final List<Size> sizes;

  /// What the list on [page] says of the record once saved.
  final List<String> listed;

  /// The other place the record is opened from; `{id}` in a control stands for the id of the saved record.
  final String secondPage;
  final List<String> reopen;

  /// What the record says once opened there.
  final List<String> detail;
}

/// The running Demo app of one walk.
class RoleApp {
  RoleApp._(this.tester, this._journey, this.app);

  final WidgetTester tester;
  final DemoJourney _journey;

  /// The container the business screens read from.
  final ProviderContainer app;

  /// The call stack of each window opened over a page since the last tap began.
  final _launches = <String>[];

  /// The Demo's data.
  DemoFixture get fixture => _journey.fixture;

  /// The business the walker is in.
  Workspace get workspace => app.read(currentWorkspaceProvider).value!;

  /// Starts the app as [walker] in a window of [size].
  static Future<RoleApp> start(WidgetTester tester, Walker walker, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start(persona: walker.persona);
    addTearDown(journey.dispose);
    journey.root
        .read(pendingDemoLinkProvider.notifier)
        .hold(DemoLink.parse({'space': walker.space, 'persona': walker.persona.name}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    // the business of the link is entered over several frames; the app's own container exists only afterwards
    await tester.pumpAndSettle();
    final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final walk = RoleApp._(tester, journey, app);
    // The Demo delivers its goods, and invoices them, when its stock is first read. It is read here, or a page that reads
    // it halfway through a walk would look like one that wrote those invoices.
    if (walker.signedIn) app.read(stockRegistryProvider);
    // The window watch is told of a window while the call that opens it is still on the stack: the only place where the
    // launch site can be read from outside without changing the app.
    final scrim = app.read(deskModalObserverProvider).scrim;
    scrim.addListener(() {
      if (scrim.value != null) walk._launches.add(StackTrace.current.toString());
    });
    if (!walker.signedIn) {
      await journey.fixture.auth.signOut();
      await walk.settle();
    }
    return walk;
  }

  /// Lets reads and page transitions finish. Not pumpAndSettle: some pages keep an animation running.
  Future<void> settle([int frames = 16]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Opens the page at [path].
  Future<void> go(String path) async {
    app.read(routerProvider).go(path);
    await settle(20);
    expect(tester.takeException(), isNull, reason: 'the page $path fails at ${sizeName(tester.view.physicalSize)}');
  }

  /// The window on top of the page, or null. Read from the route each window's scope holds: asking for a window's route
  /// the usual way would make the test a dependant of the tree and fail the framework's own checks.
  Element? get window {
    Element? top;
    for (final e in find.byWidgetPredicate((w) => w.runtimeType.toString().startsWith('_ModalScope<')).evaluate()) {
      if ((e.widget as dynamic).route is PopupRoute) top = e;
    }
    return top;
  }

  /// Everything on top: the open window, or else the whole app.
  Finder get _top {
    final open = window;
    return open == null ? find.byType(DeskiloApp) : find.byElementPredicate((e) => e == open);
  }

  /// The control called [name] on top.
  Finder _named(String name) {
    var within = _top;
    final path = name.split('>');
    for (final row in path.take(path.length - 1)) {
      within = find.descendant(of: within, matching: find.byKey(ValueKey(row)));
    }
    final last = path.last;
    return find.descendant(
      of: within,
      matching: last.startsWith('text:') ? find.text(last.substring(5)) : find.byKey(ValueKey(last)),
    );
  }

  /// The control one of the names in [names] stands for, scrolled into view. A list builds its rows as they come near, so
  /// a control not found yet is looked for further down.
  Future<Finder> reach(String names) async {
    Finder? here() {
      for (final n in names.split('|')) {
        final f = _named(n);
        if (f.evaluate().isNotEmpty) return f.first;
      }
      return null;
    }

    var found = here();
    if (found == null) await _throughLists(() => (found = here()) != null);
    expect(found, isNotNull, reason: 'no control "$names" on screen');
    await tester.ensureVisible(found!);
    await tester.pump(const Duration(milliseconds: 300));
    return found!;
  }

  /// Moves every vertical list on top from its start to its end, most of a window at a time, until [done] answers true.
  Future<void> _throughLists(bool Function() done) async {
    for (final e in find.descendant(of: _top, matching: find.byType(Scrollable)).evaluate().toList()) {
      if (!e.mounted) continue;
      final position = ((e as StatefulElement).state as ScrollableState).position;
      // a calendar scrolls for ever: there is no end to read it to
      if (position.axis != Axis.vertical || !position.hasContentDimensions || !position.maxScrollExtent.isFinite) continue;
      final before = position.pixels;
      // a list that grows as it is read is left after a hundred steps
      for (var at = 0.0, step = 0; e.mounted && step < 100; at += position.viewportDimension * 0.8 + 1, step++) {
        final end = position.maxScrollExtent;
        position.jumpTo(at < end ? at : end);
        await tester.pump(const Duration(milliseconds: 50));
        if (done()) return;
        if (at >= end) break;
      }
      if (e.mounted) position.jumpTo(before.clamp(0, position.maxScrollExtent));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Taps the control [names] stands for; a control that something covers fails.
  Future<void> tap(String names) async {
    if (names.startsWith('?')) {
      if (_named(names.substring(1)).evaluate().isEmpty) return;
      return tap(names.substring(1));
    }
    final target = await reach(names);
    expectPressable(target, names);
    // a window of the same colour as the one under it would not be told apart, so the watch starts from none
    app.read(deskModalObserverProvider).scrim.value = null;
    await tester.pump();
    _launches.clear();
    await tester.tap(target, warnIfMissed: false);
    await settle();
    expect(tester.takeException(), isNull, reason: 'tapping "$names" fails');
  }

  /// Fails unless the middle of [target] is in the window and is what a finger there would meet.
  void expectPressable(Finder target, String names) {
    final box = tester.renderObject<RenderBox>(target);
    final middle = box.localToGlobal(box.size.center(Offset.zero));
    final screen = Offset.zero & tester.view.physicalSize;
    expect(screen.contains(middle), isTrue, reason: '"$names" is off the screen at $middle');
    bool inside(Object? met) {
      for (var at = met is RenderObject ? met : null; at != null; at = at.parent) {
        if (at == box) return true;
      }
      return false;
    }

    // the words of a label are a target of their own, which is no part of the render tree
    final met = tester.hitTestOnBinding(middle).path.map((p) => p.target).firstWhere((t) => t is RenderObject);
    expect(inside(met), isTrue, reason: '"$names" is covered at $middle by $met');
  }

  /// Types each text of [entries] into its field.
  Future<void> type(Map<String, String> entries) async {
    for (final MapEntry(:key, :value) in entries.entries) {
      final field = await reach(key);
      await tester.enterText(find.descendant(of: field, matching: find.byType(EditableText), matchRoot: true).first, value);
      await settle(3);
    }
  }

  /// The words in the open window, or on the page when none is open, from the top of its lists to their end.
  Future<String> read() async {
    final words = <String>{};
    bool collect() {
      // a closed choice keeps the words it offers off stage; in a window they are part of what it shows
      final all = find.descendant(
        of: _top,
        matching: find.byWidgetPredicate((w) => w is Text || w is EditableText, skipOffstage: window == null),
        skipOffstage: window == null,
      );
      for (final e in all.evaluate()) {
        words.add(switch (e.widget) {
          final Text t => t.data ?? t.textSpan?.toPlainText() ?? '',
          final EditableText t => t.controller.text,
          _ => '',
        });
      }
      return false;
    }

    collect();
    await _throughLists(collect);
    // the formatter's no-break spaces read as spaces
    return words.join('\n').replaceAll(RegExp(r'[^\S\n]'), ' ');
  }

  /// The manifest rows the window on top may have been opened by, from the call stacks of the last tap.
  Set<String> get openedRows {
    final built = <String>{
      for (final e in find.descendant(of: _top, matching: find.byWidgetPredicate((_) => true)).evaluate())
        '${e.widget.runtimeType}'.split('<').first,
    };
    return {for (final stack in _launches) ...rowsOf(stack, built)};
  }

  /// What is stored now: the records most writes touch, and those [of] the walk names.
  Future<List<String>> stored(Future<List<String>> Function(RoleApp app)? of) async {
    final money = fixture.money;
    return [
      for (final i in money.invoices) 'invoice ${i.id} ${i.hashCode}',
      for (final l in money.ledger) 'ledger ${l.id} ${l.hashCode}',
      for (final s in money.services) 'service ${s.id} ${s.hashCode}',
      for (final p in money.packages) 'package ${p.id} ${p.hashCode}',
      for (final e in fixture.events.events) 'event ${e.id} ${e.hashCode}',
      if (app.read(currentWorkspaceProvider).value case final w?)
        for (final r in await app.read(reservationRepositoryProvider).fetchAllForExport(w.id))
          'booking ${r.id} ${r.status} ${r.startsAt} ${r.endsAt}',
      if (of != null) ...await of(this),
    ];
  }

  /// Leaves the open window by [control], or by the system's back, throwing a draft away where the app asks.
  Future<void> leave(String control) async {
    final open = window;
    if (control == 'back') {
      await tester.binding.handlePopRoute();
      await settle();
    } else {
      await tap(control);
    }
    if (find.byKey(const ValueKey('unsaved-changes-discard')).evaluate().isNotEmpty) await tap('unsaved-changes-discard');
    expect(open != null && open == window, isFalse, reason: 'the window is still open after "$control"');
  }

  /// Takes the app down and lets the timers of its pages run out.
  Future<void> end() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
    // each test starts the whole app: the pictures of the last one are not kept for the next
    imageCache
      ..clear()
      ..clearLiveImages();  }
}

/// Declares the tests of [role]: each walk at each of its sizes, then each write once at each of its own.
void walkRole(String role, Walker walker, List<SurfaceWalk> walks, {List<SurfaceWrite> writes = const []}) {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final walk in walks) {
    // One app for the sizes of a walk: a Demo with all its businesses is large, and every app started stays in memory
    // until the file ends. The page is opened again at each size.
    testWidgets('$role: ${walk.name}', (tester) async {
      final app = await RoleApp.start(tester, walker, walk.sizes.first);
      for (final size in walk.sizes) {
        tester.view.physicalSize = size;
        try {
          await _walk(app, walk);
        } on TestFailure catch (e) {
          fail('$role: ${walk.name} at ${sizeName(size)}: ${e.message}');
        }
      }
      await app.end();
    });
  }
  for (final write in writes) {
    for (final size in write.sizes) {
      testWidgets('$role: ${write.name} at ${sizeName(size)}', (tester) => _write(tester, walker, write, size));
    }
  }
}

/// Opens, reads and leaves one surface.
Future<void> _walk(RoleApp app, SurfaceWalk walk) async {
  await app.go(walk.page);
  final before = await app.stored(walk.store);
  for (final t in walk.taps) {
    await app.tap(t);
  }
  expect(app.window, isNotNull, reason: 'nothing opened over ${walk.page}');
  expect(app.openedRows, {walk.row});
  final facts = await walk.facts(app);
  expect(facts, isNotEmpty);
  final shown = await app.read();
  for (final fact in facts) {
    if (fact.startsWith('key:')) {
      await app.reach(fact.substring(4));
    } else if (fact.startsWith('line:')) {
      expect(shown.split('\n'), contains(fact.substring(5)));
    } else {
      expect(shown, contains(fact));
    }
  }
  app.expectPressable(await app.reach(walk.last), walk.last);
  await app.type(walk.type);
  await app.leave(walk.leave);
  // a nested surface leaves the one it was opened from on screen
  while (app.window != null) {
    await app.leave('back');
  }
  final after = await app.stored(walk.store);
  expect(after, before, reason: 'leaving the surface wrote ${after.toSet().difference(before.toSet())}');
}

/// Saves one record, reads it in the list it was made from, then opens it from its second place.
Future<void> _write(WidgetTester tester, Walker walker, SurfaceWrite write, Size size) async {
  final app = await RoleApp.start(tester, walker, size);
  await app.go(write.page);
  final before = await write.store(app);
  for (final t in write.open) {
    await app.tap(t);
  }
  await app.type(write.type);
  await app.tap(write.save);
  final after = await write.store(app);
  expect(after, hasLength(before.length + write.added));
  expect(after.toSet().difference(before.toSet()), hasLength(1), reason: 'one save changes one record');
  final list = await app.read();
  for (final fact in write.listed) {
    expect(list, contains(fact));
  }
  final id = after.toSet().difference(before.toSet()).single.split(' ').first;
  final reopen = [for (final t in write.reopen) t.replaceAll('{id}', id)];
  await app.go(write.secondPage);
  for (final t in reopen.take(reopen.length - 1)) {
    await app.tap(t);
  }
  await app.tap(reopen.last);
  final detail = await app.read();
  for (final fact in write.detail) {
    expect(detail, contains(fact));
  }
  await app.end();
}
