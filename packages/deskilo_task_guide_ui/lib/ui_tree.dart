// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is read of the element tree of any app: a walk without recursion, the
// innermost tap detector under a pointer, the string key that names a control,
// the words a widget shows, and the one mounted control a guide points at.
// Reads only; it records nothing.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'control_names.dart';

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

/// The mounted controls that [names] calls [target] (by their key or its pattern), on the route on top. One that is
/// there once counts wherever it is scrolled to. Of several only those a person can see count: one is the control
/// that is meant, more than one is for the person to choose from.
List<Element> controlsNamed(String target, ControlNames names) {
  final found = <Element>[];
  var seen = 0;
  walkElements(
    (e) {
      final key = e.widget.key;
      if (key is ValueKey<String> && (key.value == target || names.nameOf(key.value) == target)) {
        final route = ModalRoute.of(e);
        // A name inside a control of the same name is that one control.
        if ((route == null || route.isCurrent) && !found.any((outer) => _holds(outer, e))) found.add(e);
      }
      return ++seen < 40000;
    },
    skip: (w) => (w is TickerMode && !w.enabled) || (w is Offstage && w.offstage),
  );
  return found.length < 2 ? found : found.where(_canBeSeen).toList();
}

/// The one control [target] means among [names]; null when it is not on screen or cannot be told from another. The live guide
/// points at it; it never guesses.
Element? controlNamed(String target, ControlNames names) => switch (controlsNamed(target, names)) {
  [final only] => only,
  _ => null,
};

/// Whether [inner] stands inside [outer].
bool _holds(Element outer, Element inner) {
  var inside = false;
  inner.visitAncestorElements((e) {
    inside = identical(e, outer);
    return !inside;
  });
  return inside;
}

/// Whether [e] takes room on the screen, and nothing around it hides it.
bool _canBeSeen(Element e) {
  final box = e.renderObject;
  if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) return false;
  final view = View.of(e);
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  if (!(box.localToGlobal(Offset.zero) & box.size).overlaps(screen)) return false;
  var shown = true;
  e.visitAncestorElements((parent) {
    final w = parent.widget;
    if ((w is Visibility && !w.visible) || (w is Opacity && w.opacity == 0)) shown = false;
    return shown;
  });
  return shown;
}

/// Whether [inner] is [outer] or lies inside it.
bool isWithin(Element inner, Element outer) {
  var within = identical(inner, outer);
  if (!within) inner.visitAncestorElements((e) => !(within = identical(e, outer)));
  return within;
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
