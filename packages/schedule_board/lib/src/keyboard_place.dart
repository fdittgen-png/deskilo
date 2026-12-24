// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

import 'stops.dart';

/// Where the keyboard is on a board, and where it comes back to. A window it was left for may have moved the item, and an
/// item may be away until a question is answered: the keyboard is at that item again as soon as it is there.
class KeyboardPlace<T> {
  KeyboardPlace(this.stops);

  /// What there is to go to now.
  final List<Stop<T>> Function() stops;

  /// The item or the free time the keyboard is at; null while it is elsewhere.
  final at = ValueNotifier<Object?>(null);

  /// Where it was last, or a pointer last.
  Rect? _last;

  /// The item it left, or a pointer opened.
  Object? _left;

  Stop<T>? get here => at.value == null ? null : _named(at.value);

  /// Whether that is the stop called [key] at [rect]: an item of several days lies at several places.
  bool isAt(Object key, Rect rect) => at.value == key && here?.rect == rect;

  void goTo(Object key, Rect rect) {
    _left = null;
    _last = rect;
    at.value = key;
  }

  /// Goes to what it left once that is there, until then to what lies at its place. False when nothing does.
  bool goBack() {
    final left = _named(_left);
    final back = left ?? stops().where((stop) => _last?.overlaps(stop.rect) ?? false).firstOrNull;
    if (back == null) return false;
    if (left != null) {
      _last = left.rect;
      _left = null;
    }
    at.value = back.key;
    return true;
  }

  /// The board changed under it.
  void follow() {
    if (at.value == null) return;
    if (here == null) _left ??= at.value;
    if (_left != null) goBack();
  }

  void leave() {
    _left ??= at.value;
    at.value = null;
  }

  /// A pointer opened [item] at [rect], or took the time there.
  void pointed(Rect rect, {Object? item}) {
    _last = rect;
    _left = item;
  }

  /// What it carries lies at [rect] now.
  void carried(Rect rect) => _last = rect;

  /// The stop to go to in [direction]; the first one where it was nowhere yet. Null past the last.
  Stop<T>? next(TraversalDirection direction, {required DateTime now}) => switch (here?.rect ?? _last) {
    null => first(now),
    final from => nextStop(stops(), from, direction),
  };

  /// The earliest item that is not over yet, else the first of all.
  Stop<T>? first(DateTime now) {
    final all = stops();
    return all.where((s) => (s.item?.end ?? s.free!.end).isAfter(now)).firstOrNull ?? all.firstOrNull;
  }

  Stop<T>? _named(Object? key) => stops().where((stop) => stop.key == key).firstOrNull;

  void dispose() => at.dispose();
}
