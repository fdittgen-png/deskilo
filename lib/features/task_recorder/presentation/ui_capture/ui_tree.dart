// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2142 — what the generic capture reads of the element tree: a walk without recursion, the innermost tap
// detector under a pointer, the string key that names a control, the words a widget shows, and (#1867) the one
// mounted control a guide points at. Reads only; it records nothing. #4746 -- apart from the capture's state.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'ui_key_names.dart';

/// Visits the element tree from [from] (the root by default) in document order without recursion, so a deep tree
/// costs no stack; [visit] returning false stops the walk, [skip] prunes a subtree.
void walkElements(Object? Function(Element e) visit, {Element? from, bool Function(Widget w)? skip}) {
  final start = from ?? WidgetsBinding.instance.rootElement;
  if (start == null) return;
  final stack = <Element>[start];
  while (stack.isNotEmpty) {
    final e = stack.removeLast();
    if (skip != null && skip(e.widget)) continue;
    if (visit(e) == false) return;
    final children = <Element>[];
    e.visitChildElements(children.add);
    stack.addAll(children.reversed);
  }
}

/// #1867 — the mounted control the recorder would name [target] (its key or its pattern), on the route on top;
/// null when it is not on screen, or not once. The live guide points at it; it never guesses another one.
Element? controlNamed(String target) {
  Element? found;
  var matches = 0;
  var seen = 0;
  walkElements(
    (e) {
      final key = e.widget.key;
      if (key is ValueKey<String> && (key.value == target || nameOfUiKey(key.value) == target)) {
        final route = ModalRoute.of(e);
        if (route == null || route.isCurrent) {
          found = e;
          matches++;
        }
      }
      return ++seen < 40000;
    },
    skip: (w) => (w is TickerMode && !w.enabled) || (w is Offstage && w.offstage),
  );
  return matches == 1 ? found : null;
}

/// The innermost gesture detector under the pointer that handles taps: the hit render objects are matched to
/// their elements in one walk, deepest first.
Element? tappedElement(HitTestResult result) => tapDetectorsIn(result).firstOrNull;

/// The gesture detector for taps that [listener] belongs to: what a button's ink builds, whose listener sits
/// directly inside it.
Element? _tapDetectorOf(Element listener) {
  Element? detector;
  listener.visitAncestorElements((parent) {
    final w = parent.widget;
    if (w is RawGestureDetector && w.gestures.containsKey(TapGestureRecognizer)) detector = parent;
    return false;
  });
  return detector;
}

/// The first gesture detector for taps inside [root]: the focus of a button lies just around its own.
Element? tapDetectorWithin(Element root) {
  Element? found;
  var seen = 0;
  walkElements((e) {
    if (e.widget is Listener) found = _tapDetectorOf(e);
    return found == null && ++seen < 60;
  }, from: root);
  return found;
}

/// Every gesture detector for taps under the pointer, innermost first.
List<Element> tapDetectorsIn(HitTestResult result) {
  final hit = <RenderObject, int>{};
  var depth = 0;
  for (final entry in result.path) {
    final target = entry.target;
    if (target is RenderObject) hit.putIfAbsent(target, () => depth++);
  }
  final found = <({int at, Element detector})>[];
  void visit(Element e) {
    if (e is RenderObjectElement && e.widget is Listener) {
      final at = hit[e.renderObject];
      final detector = at == null ? null : _tapDetectorOf(e);
      if (at != null && detector != null) found.add((at: at, detector: detector));
    }
  }

  walkElements(visit);
  found.sort((a, b) => a.at.compareTo(b.at));
  return [for (final f in found) f.detector];
}

/// The control's string key: the nearest above [from] within the control (the walk stops at another control, a
/// scrollable, a scaffold or a navigator, whose keys name something else), else the first inside it (a key on a
/// segment's label).
({String key, Element element})? keyedAncestor(Element from, {bool control = true}) {
  ({String key, Element element})? found;
  var steps = 0;
  bool check(Element e) {
    final key = e.widget.key;
    if (key is ValueKey<String>) {
      found = (key: key.value, element: e);
      return false;
    }
    final w = e.widget;
    if (w is Scrollable || w is Scaffold || w is Navigator) return false;
    // Another control above this one: its key is not this control's.
    if (control && steps > 0 && w is RawGestureDetector) return false;
    return ++steps < 40;
  }

  if (check(from)) from.visitAncestorElements(check);
  if (found != null) return found;
  // A key on what the control shows (a segment's label): inside it.
  var seen = 0;
  walkElements((e) {
    final key = e.widget.key;
    if (!identical(e, from) && key is ValueKey<String>) {
      found = (key: key.value, element: e);
      return false;
    }
    return ++seen < 200;
  }, from: from);
  return found;
}

/// The words [w] shows: a text, a tooltip, an icon button's tooltip or a semantics label.
String? textOfWidget(Widget w) => switch (w) {
      Text(:final data?) => data,
      RichText(:final text) => text.toPlainText(),
      Tooltip(:final message?) => message,
      final IconButton button => button.tooltip,
      Semantics(properties: SemanticsProperties(:final label?)) => label,
      _ => null,
    };
