// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A widget of Me's kit as a page of Me shows it: in the theme the Me layer wears, on a window of the width asked for.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/ui/me_kit/me_theme.dart';
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The theme of Me's pages, light or [dark].
ThemeData meTheme({bool dark = false}) => meThemeFrom(
  dark ? DeskiloTheme.dark(brand: MeTokens.light.accent) : DeskiloTheme.light(brand: MeTokens.light.accent),
);

/// Opens [home] on a window of [width] by [height] and lets it settle; a second call begins anew. [inMe] false: the same in
/// the theme of a business.
Future<void> pumpInMe(
  WidgetTester tester,
  Widget home, {
  double width = 390,
  double height = 800,
  double textScale = 1,
  bool reduced = false,
  bool inMe = true,
  Locale? locale,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      child: MaterialApp(
        theme: inMe ? meTheme() : DeskiloTheme.light(brand: MeTokens.light.accent),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reduced),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// [children] as the list of a page.
Widget meList(List<Widget> children) => Scaffold(body: ListView(children: children));

/// Where [finder] stands on the window.
Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);

/// A button with the text [label] that does [act] with its own context.
Widget opener(String label, void Function(BuildContext context) act) => Scaffold(
  body: Center(
    child: Builder(builder: (context) => TextButton(onPressed: () => act(context), child: Text(label))),
  ),
);
