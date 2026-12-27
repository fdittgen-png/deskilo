// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The steps the walks through customer projects share: the whole Demo app is entered as one person, every page is
// reached as it is reached in the app, and each step waits for what the page shows instead of a number of frames.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/presentation/demo_environment.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/demo_journey.dart';
import '../helpers/screens/demo_journeys.dart' show enterFromMyPlaces, pumpDemo;

/// A phone and a desk.
const walkPhone = Size(390, 844), walkDesk = Size(1440, 900);

/// One walk: the app of the Demo in one window, and the hands that press and type in it.
class ProjectWalk {
  ProjectWalk._(this.tester, this.journey);

  final WidgetTester tester;
  final DemoJourney journey;

  /// Enters the Demo as [persona] in a window of [size] with the app in [language].
  static Future<ProjectWalk> begin(
    WidgetTester tester, {
    DemoPersona persona = DemoPersona.member,
    Size size = walkPhone,
    String language = 'en',
  }) async {
    final walk = ProjectWalk._(tester, await pumpDemo(tester, persona: persona, openHub: false, size: size));
    // the words and the amounts follow the language the person has chosen in the app
    final app = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);
    await app.read(localeControllerProvider.notifier).set(Locale(language));
    for (var i = 0; i < 100 && walk.l10n.localeName != language; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(walk.l10n.localeName, language);
    return walk;
  }

  /// What has the key [name].
  Finder key(String name) => find.byKey(ValueKey(name));

  /// What has a key that begins with [prefix].
  Finder keyFrom(String prefix) => find.byWidgetPredicate(
    (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix),
    description: 'a key from "$prefix"',
  );

  /// Lets the page draw until [what] is there; what the page shows instead is said when it never comes.
  Future<void> until(Finder what, {String? reason}) async {
    for (var i = 0; i < 100 && what.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (what.evaluate().isEmpty) fail('${reason ?? 'the page never shows'}: $what\n${shown()}');
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Lets the page draw until [what] is gone.
  Future<void> untilGone(Finder what, {String? reason}) async {
    for (var i = 0; i < 100 && what.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (what.evaluate().isNotEmpty) fail('${reason ?? 'the page still shows'}: $what\n${shown()}');
  }

  /// Looks at the Demo as [persona], through the control of its bar.
  Future<void> viewAs(DemoPersona persona) async {
    await tester.tap(find.byKey(DemoControls.viewAsKey));
    await until(find.byKey(DemoControls.viewAsOption(persona)));
    await tester.tap(find.byKey(DemoControls.viewAsOption(persona)));
    await untilGone(find.byKey(DemoControls.viewAsOption(persona)));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The address the app stands on.
  String get path => _router.routerDelegate.currentConfiguration.last.matchedLocation;

  GoRouter get _router => GoRouter.of(tester.element(find.byType(Scaffold).first));

  /// Goes to [address], as a link or the menu does, and waits for [what].
  Future<void> go(String address, Finder what) async {
    _router.go(address);
    await until(what, reason: address);
  }

  /// Enters the business [id] from My places.
  Future<void> enter(String id) => enterFromMyPlaces(tester, id);

  /// Waits for [what]; a long page builds only what is near, so it is scrolled down where [what] is not built yet.
  Future<void> reach(Finder what, {String? reason}) async {
    for (var i = 0; i < 20 && what.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 40 && what.evaluate().isEmpty; i++) {
      final lists = [
        for (final e in find.byType(Scrollable).hitTestable().evaluate())
          if ((e as StatefulElement).state case final ScrollableState s
              when s.position.axis == Axis.vertical && s.position.extentAfter > 0)
            s.position,
      ];
      if (lists.isEmpty) break;
      lists.last.jumpTo((lists.last.pixels + 300).clamp(0, lists.last.maxScrollExtent));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await until(what, reason: reason);
  }

  /// Brings [what] to the middle of the window and presses it.
  Future<void> press(Finder what) async {
    await reach(what);
    await Scrollable.ensureVisible(tester.element(what.first), alignment: 0.5);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(what.first);
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Presses what has the key [phone], or [desk] where a wide window draws a table instead of cards.
  Future<void> pressOneOf(String phone, String desk) async {
    final either = find.byWidgetPredicate((w) => w.key == ValueKey(phone) || w.key == ValueKey(desk));
    await press(either);
  }

  /// Presses what has the key [name].
  Future<void> pressKey(String name) => press(key(name));

  /// Types [text] into the field with the key [name].
  Future<void> type(String name, String text) async {
    await reach(key(name));
    await Scrollable.ensureVisible(tester.element(key(name)), alignment: 0.5);
    await tester.enterText(key(name), text);
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Saves the form whose button has the key [button] and waits until it is closed.
  Future<void> save(String button) async {
    await pressKey(button);
    await untilGone(key(button), reason: 'the form stays open');
  }

  /// What [what] finds inside the part of the page with the key [part].
  Finder within(String part, Finder what) => find.descendant(of: key(part), matching: what, matchRoot: true);

  /// The words of the app in the language the page is shown in.
  AppLocalizations get l10n => AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;

  /// The amount [english], written with the decimal sign of the page's language, wherever the currency stands.
  String money(String english) => l10n.localeName == 'de' ? english.replaceAll('.', ',') : english;

  /// The id of the one card among those with a key from [prefix] whose own part, [part] with that id, says [label].
  Future<String> _idOf(String prefix, String part, String label) async {
    List<String> ids() => [
      for (final e in keyFrom(prefix).evaluate())
        if ((e.widget.key! as ValueKey<String>).value.substring(prefix.length) case final id
            when within('$part$id', find.textContaining(label)).evaluate().isNotEmpty)
          id,
    ];
    await reach(find.textContaining(label));
    for (var i = 0; i < 50 && ids().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (ids() case [final id]) return id;
    fail('not one "$label" but ${ids()}\n${shown()}');
  }

  /// The id of the entry on the open project's work that is called [label]; there is exactly one.
  Future<String> entryNamed(String label) => _idOf('project-entry-tick-', 'project-entry-', label);

  /// The id of the time on the member's own page that is called [label]; there is exactly one.
  Future<String> memberTimeNamed(String label) => _idOf('member-time-state-', 'member-time-', label);

  /// Presses [act] on the milestone called [title] of the open project.
  Future<void> pressMilestone(String act, String title) async =>
      pressKey('milestone-$act-${await _idOf('milestone-$act-', 'milestone-', title)}');

  /// Opens what waits for a decision with the bell of the bar; the id of the request that names [label].
  Future<String> openDecision(String label) async {
    await pressKey('shell-events-bell');
    await reach(find.textContaining(label), reason: 'the request stands among what waits for a decision');
    const prefix = 'waiting-request-';
    final request = find.descendant(
      of: find.ancestor(of: find.textContaining(label), matching: find.byType(Card)).first,
      matching: keyFrom(prefix),
    );
    await until(request);
    return (tester.widget(request.first).key! as ValueKey<String>).value.substring(prefix.length);
  }

  /// The words of the entry [id] of the open project's work that contain [text].
  Finder inEntry(String id, String text) => within('project-entry-$id', find.textContaining(text));

  /// Makes one draft of the work that is ticked; the invoice editor opens over it.
  Future<void> invoiceSelected() async {
    await pressKey('project-work-invoice');
    await pressKey('project-choice-create');
    await until(key('standalone-composer'), reason: 'the invoice editor opens over the draft');
  }

  /// Has the open draft checked and brings what the server made of it into sight.
  Future<void> checkDraft() async {
    await pressKey('standalone-check');
    await reach(key('standalone-preview'), reason: 'the draft can be issued');
  }

  /// Issues the checked draft and waits for the page of the invoice.
  Future<void> issue() async {
    await pressKey('standalone-issue');
    await until(keyFrom('invoice-page-summary'), reason: 'the invoice opens once it is issued');
  }

  /// What the page shows now, for the message of a step that failed: its address, its keys and its words.
  String shown() {
    final keys = <String>{}, words = <String>[];
    for (final element in find.byWidgetPredicate((_) => true).evaluate()) {
      final widget = element.widget;
      if (widget.key case ValueKey<String>(:final value)) keys.add(value);
      if (widget is Text) words.add(widget.data ?? widget.textSpan?.toPlainText() ?? '');
    }
    return 'at $path\nkeys: ${keys.join(' ')}\nwords: ${words.join(' | ')}';
  }
}
