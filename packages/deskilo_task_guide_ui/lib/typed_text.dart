// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a page holds text that somebody typed and nobody saved. Many
// forms have no guard of their own, so a guide that is about to open
// another page asks this first. The text is only compared, in memory: it
// is never recorded, logged or sent.
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

/// Follows the fields a person goes into, and what they held before.
class TypedText {
  final Map<EditableTextState, String> _before = {};

  /// Notes the field that [node] belongs to, when it is one to type in. A
  /// search box holds nothing to save.
  void focused(FocusNode? node) {
    _before.removeWhere((field, _) => !field.mounted);
    final context = node?.context;
    if (context == null || !context.mounted) return;
    final field = context.findAncestorStateOfType<EditableTextState>();
    if (field == null ||
        field.widget.readOnly ||
        field.widget.textInputAction == TextInputAction.search) {
      return;
    }
    _before.putIfAbsent(field, () => field.widget.controller.text);
  }

  /// What the fields hold now is kept: a command of the page succeeded.
  void saved() =>
      _before.updateAll((field, _) => field.mounted
          ? field.widget.controller.text
          : '');

  /// Whether a field on screen holds something else than before.
  bool get unsaved => _before.entries.any(
    (e) => e.key.mounted && e.key.widget.controller.text != e.value,
  );
}
