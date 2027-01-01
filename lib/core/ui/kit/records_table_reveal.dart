// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3619 — the row the arrows stand on stays in view. A row has a minimum
// height, not a fixed one (a name on two lines, a larger text scale), so a
// built row is revealed by its own context. A row not built yet (past the
// lazily built ones) is first estimated at the minimum height, then looked
// for again after each frame, one viewport further in the direction of
// travel, a few frames at most.
//
// A table is rows or cards, by the room its last columns have, and changes
// from one to the other under a person who works in it. [RecordsPlace] is
// what both share: the keyboard, and where in the list the person is.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The rows of one table, by key, and the reveal of the one focused.
class RowReveal {
  RowReveal(this._scroll, this._mounted);

  /// The scroll of the rows; of cards, that of the page, which needs none of its own.
  final ScrollController? _scroll;

  /// Whether the table is still there.
  final bool Function() _mounted;
  final _keys = <String, GlobalKey>{};

  /// How many frames a jump looks for its row before giving up.
  static const int _tries = 6;

  ScrollPosition? get _position => switch (_scroll) {
    final scroll? when scroll.hasClients => scroll.position,
    _ => null,
  };

  /// The key the row of [rowKey] is built under.
  GlobalKey keyOf(String rowKey) => _keys.putIfAbsent(rowKey, GlobalKey.new);

  /// Brings the row of [rowKey], at [index], into view; [down] is the
  /// direction of travel.
  void reveal(
    String rowKey,
    int index,
    double rowHeight, {
    required bool down,
  }) {
    // A table as high as its rows has them all built, and its page scrolls.
    if (_revealBuilt(rowKey, down: down)) return;
    final p = _position;
    if (p == null) return;
    final extent = rowHeight + 1; // content-fit: a row and its divider
    p.jumpTo(
      (index * extent).clamp(p.minScrollExtent, p.maxScrollExtent),
    );
    _afterFrame(rowKey, down: down, tries: _tries);
  }

  /// #4689 -- brings the built row of [rowKey] into the window when it is not wholly there: a page holding several
  /// tables may have scrolled past this one, either way, while another held the keys.
  void bringIn(String rowKey) {
    final target = _keys[rowKey]?.currentContext;
    final box = target?.findRenderObject();
    if (target == null || !target.mounted || box is! RenderBox || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final window = Offset.zero & MediaQuery.sizeOf(target);
    if (rect.intersect(window).height >= rect.height - 0.5) return;
    unawaited(Scrollable.ensureVisible(target, alignment: 0.5));
  }

  /// Brings the built row of [rowKey] into view; false while not built.
  bool _revealBuilt(String rowKey, {required bool down}) {
    final target = _keys[rowKey]?.currentContext;
    if (target == null || !target.mounted) return false;
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignmentPolicy: down
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ),
    );
    return true;
  }

  void _afterFrame(String rowKey, {required bool down, required int tries}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = _position;
      if (!_mounted() || p == null) return;
      if (_revealBuilt(rowKey, down: down) || tries <= 0) return;
      final step = down ? p.viewportDimension : -p.viewportDimension;
      p.jumpTo(
        (p.pixels + step).clamp(p.minScrollExtent, p.maxScrollExtent),
      );
      _afterFrame(rowKey, down: down, tries: tries - 1);
    });
  }

  /// How far under the top of what scrolls the row of [rowKey] stands, under what is pinned there; null while it is not
  /// built.
  ({double top, ScrollPosition scroll})? _at(String rowKey) {
    final row = _keys[rowKey]?.currentContext;
    final box = row?.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(box);
    final scroll = row == null ? null : Scrollable.maybeOf(row)?.position;
    if (box == null || viewport == null || scroll == null) return null;
    return (top: viewport.getOffsetToReveal(box, 0).offset - scroll.pixels, scroll: scroll);
  }

  /// Whether the top of the row of [rowKey] is in view.
  bool _inView(String rowKey) => switch (_at(rowKey)) {
    (:final top, :final scroll) => top > -0.5 && top < scroll.viewportDimension,
    null => false,
  };

  /// The first of [rowKeys], in the order they are shown, whose top is in view; null when none is.
  String? _firstInView(List<String> rowKeys) => rowKeys.where(_inView).firstOrNull;

  /// Scrolls until the row of [rowKey], one of [rowKeys], is built, and brings it into view by [policy]. A row that is not
  /// built is looked for as far away as the built ones are high.
  Future<void> _bring(String rowKey, List<String> rowKeys, ScrollPositionAlignmentPolicy policy) async {
    for (var i = 0; i < _tries; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!_mounted()) return;
      final row = _keys[rowKey]?.currentContext;
      if (row != null && row.mounted) return Scrollable.ensureVisible(row, alignmentPolicy: policy);
      final built = [
        for (final (i, key) in rowKeys.indexed)
          if (_at(key) case final at?) (index: i, top: at.top, scroll: at.scroll),
      ];
      if (built.isEmpty) return;
      final high = (built.last.top - built.first.top) / math.max(1, built.last.index - built.first.index);
      final p = built.last.scroll;
      final away = built.last.top + (rowKeys.indexOf(rowKey) - built.last.index) * high;
      p.jumpTo((p.pixels + away).clamp(p.minScrollExtent, p.maxScrollExtent));
    }
  }
}

/// Where a person is in a table that is drawn as rows or as cards: kept when one becomes the other.
class RecordsPlace {
  RecordsPlace(this._mounted);

  final bool Function() _mounted;

  /// The scroll of the rows, where the table fills its page.
  final scroll = ScrollController();

  /// The keyboard in the table: on the header of the rows, or on the card of the row the arrows stand on.
  final focus = FocusNode();

  late final _rows = RowReveal(scroll, _mounted);
  late final _cards = RowReveal(null, _mounted);
  RowReveal? _drawn;

  void dispose() {
    focus.dispose();
    scroll.dispose();
  }

  /// What reveals the rows, or the [cards], the table draws now: those of [rowKeys], in their order, where the arrows stand
  /// on [focused]. Called while the table is laid out. When it was drawn the other way until now, the record that stood
  /// first is brought back to the top, unless the list stood at its beginning, and the one the keyboard stood on into view.
  RowReveal drawn({required bool cards, required List<String> rowKeys, required int focused}) {
    final before = _drawn;
    final now = _drawn = cards ? _cards : _rows;
    if (before != null && before != now) {
      final first = before._firstInView(rowKeys);
      final held = focus.hasFocus ? rowKeys.elementAtOrNull(focused) : null;
      unawaited(
        _keep(
          now,
          rowKeys,
          first: first == rowKeys.firstOrNull ? null : first,
          held: held != null && before._inView(held) ? held : null,
        ),
      );
    }
    return now;
  }

  Future<void> _keep(RowReveal now, List<String> rowKeys, {required String? first, required String? held}) async {
    if (first != null) await now._bring(first, rowKeys, ScrollPositionAlignmentPolicy.explicit);
    if (held == null) return;
    await now._bring(held, rowKeys, ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    await WidgetsBinding.instance.endOfFrame;
    if (_mounted()) focus.requestFocus();
  }
}
