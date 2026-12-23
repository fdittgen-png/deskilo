// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A form that stays open while its window changes size. Some pages of the app lay
// themselves out anew for a wide window (the booking hub, the calendar, the
// members, the cards of the tills, a record beside its list), and what stood on
// them is built again under the open form. The tests take the hardest case: the
// whole page is built anew.
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// A tablet held upright, and the same tablet turned.
const uprightWindow = Size(800, 1280), turnedWindow = Size(1280, 800);

/// Pumps [frames] of a tenth of a second: a form that is asking never settles.
Future<void> pumpFrames(WidgetTester tester, [int frames = 12]) async {
  await tester.pump();
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// [page] in the two shells of the app.
class PageInTwoShells extends StatelessWidget {
  const PageInTwoShells({super.key, required this.page});

  final Widget page;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => KeyedSubtree(key: ValueKey(room.maxWidth >= 1000), child: page),
  );
}

/// Turns the window to [size]; the page beneath the open form is built anew.
Future<void> turnWindow(WidgetTester tester, [Size size = turnedWindow]) async {
  final page = tester.element(
    find.descendant(of: find.byType(PageInTwoShells, skipOffstage: false), matching: find.byType(KeyedSubtree, skipOffstage: false)).first,
  );
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await pumpFrames(tester);
  expect(page.mounted, isFalse, reason: 'the page beneath was built anew');
}

/// Opens a form from a page with [open] (or by [press] on [page]), lets
/// [entered] fill it in, turns the window from 800 by 1280 to 1280 by 800 and
/// lets [saved] save it. Nothing may have thrown. Another address of the app
/// shows itself as text.
///
/// A dialog is not built again by the turn alone, but it is when the app changes
/// its colours: with [goesDark] the device goes dark after the turn.
Future<void> throughATurnedWindow(
  WidgetTester tester, {
  void Function(BuildContext context, WidgetRef ref)? open,
  Widget? page,
  Future<void> Function()? press,
  required Future<void> Function() entered,
  required Future<void> Function() saved,
  List<Override> overrides = const [],
  bool goesDark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = uprightWindow;
  addTearDown(tester.view.reset);
  final opener = Consumer(
    builder: (context, ref, _) {
      // A form asks the business and the member at once, so the page has them read.
      ref
        ..watch(currentWorkspaceProvider)
        ..watch(myMemberProvider);
      return Scaffold(
        body: TextButton(key: const ValueKey('open-form'), onPressed: () => open!(context, ref), child: const Text('open')),
      );
    },
  );
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => PageInTwoShells(page: page ?? opener)),
      GoRoute(path: '/:rest(.*)', builder: (_, state) => Scaffold(body: Text('at ${state.uri}'))),
    ],
  );
  addTearDown(router.dispose);
  final colours = ValueNotifier(ThemeMode.light);
  addTearDown(colours.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: ValueListenableBuilder(
        valueListenable: colours,
        builder: (_, mode, _) => MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          darkTheme: ThemeData.dark(),
          themeMode: mode,
          routerConfig: router,
        ),
      ),
    ),
  );
  await pumpFrames(tester);
  await (press ?? () => tester.tap(find.byKey(const ValueKey('open-form'))))();
  await pumpFrames(tester);
  await entered();
  await turnWindow(tester);
  if (goesDark) {
    colours.value = ThemeMode.dark;
    await pumpFrames(tester);
  }
  await saved();
  await pumpFrames(tester);
  expect(tester.takeException(), isNull);
}
