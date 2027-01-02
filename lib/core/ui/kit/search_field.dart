// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the search box of a list, a picker or a bar: what every
// screen wrote by hand as a raw text field with a search icon. It is not a form
// field: nothing is saved, the text only narrows what is shown.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_radius.dart';
import 'kit_metrics.dart';

/// Names the text field [child] for a screen reader once it holds text.
///
/// An empty field is named by its hint; the hint goes away with the first
/// letter, and the field would then be an edit field without a name.
///
/// The name comes and goes on a node that is there from the start. A node that
/// came with the first letter would be another field to the browser: with a
/// screen reader it opens that one empty, and what was typed is gone.
class NamedByHint extends StatelessWidget {
  const NamedByHint({
    required this.controller,
    required this.name,
    required this.child,
    super.key,
  });

  final TextEditingController controller;
  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        child: child,
        builder: (context, value, child) => Semantics(
          container: true,
          label: value.text.isEmpty ? null : name,
          child: child,
        ),
      );
}

/// A search box: the search [icon], a [label] or a [hint], and [onChanged] with every keystroke.
///
/// It offers a clear button (keyed [clearKey]) once something is typed; clearing calls [onChanged] with the empty
/// text. It is named for a screen reader with and without text. [fieldKey] and [focusNode] are the text field's own.
/// [action] is a button at its end (browse, filter). [bare] drops the border for a search that is the title of its
/// bar; [pill] is a filled box with round ends.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.onChanged,
    this.onSubmitted,
    this.controller,
    this.focusNode,
    this.fieldKey,
    this.icon = Icons.search,
    this.label,
    this.hint,
    this.helper,
    this.autofocus = false,
    this.dense = false,
    this.bare = false,
    this.pill = false,
    this.action,
    this.clearKey,
  });

  final ValueChanged<String> onChanged;

  /// With Enter, for a search that is sent and does not follow the letters.
  final ValueChanged<String>? onSubmitted;

  /// The page's own text, where it reads or sets it; the field's otherwise.
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final Key? fieldKey;
  final IconData icon;
  final String? label, hint, helper;
  final bool autofocus, dense, bare, pill;
  final Widget? action;
  final Key? clearKey;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  TextEditingController? _own;

  TextEditingController get _typed =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  /// What stands at the field's end: the clear button while there is text,
  /// and the page's own action.
  Widget? _end(BuildContext context, TextEditingValue value) {
    final clear = value.text.isEmpty
        ? null
        : IconButton(
            key: widget.clearKey,
            tooltip: context.l10n.searchTextClear,
            icon: const Icon(Icons.clear),
            onPressed: () {
              _typed.clear();
              widget.onChanged('');
            },
          );
    return switch ((clear, widget.action)) {
      (final c?, final a?) => Row(mainAxisSize: MainAxisSize.min, children: [c, a]),
      (final c?, null) => c,
      (null, final a) => a,
    };
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _typed,
        builder: (context, value, _) => NamedByHint(
          controller: _typed,
          // A label stays while the person types: the hint alone goes away.
          name: widget.label == null ? widget.hint ?? '' : '',
          child: TextField(
            key: widget.fieldKey,
            controller: _typed,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: widget.dense ? true : null,
              filled: widget.pill ? true : null,
              prefixIcon: widget.bare ? null : Icon(widget.icon),
              labelText: widget.label,
              hintText: widget.hint,
              helperText: widget.helper,
              helperMaxLines: KitMetrics.helpLines,
              border: switch (widget) {
                AppSearchField(bare: true) => InputBorder.none,
                AppSearchField(pill: true) => const OutlineInputBorder(
                  borderRadius: AppRadius.xlAll,
                  borderSide: BorderSide.none,
                ),
                _ => null,
              },
              suffixIcon: _end(context, value),
            ),
          ),
        ),
      );
}
