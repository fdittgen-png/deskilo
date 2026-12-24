// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of the shelf on a plain Navigator.

import 'dart:async';

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';

import 'shelf_catalogue.dart';
import 'shelf_words.dart';

/// Serves [GuideNavigator]: knows the page on top by watching the app's
/// Navigator, and opens the page a guide asks for.
class ShelfNavigator extends NavigatorObserver implements GuideNavigator {
  /// Asks [typed] whether text would be lost, and tells [onOpened] each page.
  ShelfNavigator({required this.typed, required this.onOpened});

  /// Whether the page on top holds text nobody saved.
  final bool Function() typed;

  /// Told each page that is on top from now on.
  final void Function(String page) onOpened;

  final ValueNotifier<String> _page = ValueNotifier(shelfPage);

  @override
  Listenable get changes => _page;
  @override
  bool shows(String page) => _page.value == page;
  @override
  bool isOpen(String page) => _page.value == page;
  @override
  bool lacksRecord(String page) => false;
  @override
  bool get holdsInput => typed();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _nowOn(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _nowOn(previousRoute);

  /// Says that [route] is on top; a dialog leaves the page where it is.
  void _nowOn(Route<dynamic>? route) {
    final page = route is PageRoute ? route.settings.name : null;
    if (page == null || page == _page.value) return;
    _page.value = page;
    onOpened(page);
  }

  @override
  Future<bool> open(
    String page, {
    required bool ask,
    required bool atControl,
  }) async {
    if (atControl || isOpen(page)) return true;
    final pages = navigator;
    if (pages == null || ask && !await _mayLeave(pages.context)) return false;
    if (page == shelfPage) {
      pages.popUntil((route) => route.isFirst);
    } else {
      unawaited(pages.pushNamed(page));
    }
    return true;
  }

  /// Asks the reader whether the typed text may be lost.
  Future<bool> _mayLeave(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: const Text(ShelfText.leaveQuestion),
          actions: [
            TextButton(
              key: const ValueKey('guide-leave-stay'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text(ShelfText.stay),
            ),
            TextButton(
              key: const ValueKey('guide-leave-go'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text(ShelfText.leave),
            ),
          ],
        ),
      ) ??
      false;
}
