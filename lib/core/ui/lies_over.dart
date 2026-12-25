// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What lies over a page without being a page of the router: a panel, a sheet, a question. The router does not know of it,
// so it stays where it is when the page below is changed by an address or by the browser's Back.
import 'dart:async';

import 'package:flutter/material.dart';

/// The route on top of [navigator], a page or what lies over one; null when it holds none.
Route<Object?>? _topRouteOf(NavigatorState navigator) {
  Route<Object?>? top;
  // the first route asked about is the one on top, and the yes to it closes nothing
  navigator.popUntil((route) {
    top = route;
    return true;
  });
  return top;
}

/// Whether [route] is the page a person has in front of them: on top, or under nothing but a panel, a sheet or a question.
bool isPageInFront(ModalRoute<Object?> route) {
  if (route.isCurrent) return true;
  final navigator = route.navigator;
  return navigator != null && _topRouteOf(navigator) is PopupRoute;
}

/// Closes what lies over the page in front in [navigator] once this frame is drawn, the topmost first. What holds words that
/// were not sent asks as it does on its own ×; when the person keeps them, it stays and so does all below it. A page of the
/// router is never closed, nor is what was opened after this call: it belongs to the new page.
void closeOver(NavigatorState navigator) {
  final top = _topRouteOf(navigator);
  if (top == null || _isPage(top)) return;
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => unawaited(_closeFrom(top, navigator)))
    // asked for between two frames of a page that stands still, no other frame would come
    ..ensureVisualUpdate();
}

/// Whether [route] is a page of the router, or the one everything began with.
bool _isPage(Route<Object?> route) => route.settings is Page || route.isFirst;

/// Closes [top] and then what is under it, down to the page.
Future<void> _closeFrom(Route<Object?> top, NavigatorState navigator) async {
  Route<Object?>? next = top;
  while (next != null && navigator.mounted && _topRouteOf(navigator) == next && !_isPage(next)) {
    final closed = next.popped;
    await navigator.maybePop();
    // a question may stand over it now: what is below waits for the answer
    await closed;
    next = navigator.mounted ? _topRouteOf(navigator) : null;
  }
}
