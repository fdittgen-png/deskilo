// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 -- one choice out of a list inside a form: a labelled dropdown with its
// problem under it, the kit's own control for it. A task body picks a value
// through this and never builds the raw platform control itself. #4634 -- with
// a [fieldKey] it shows the enclosing form's problem for that key, as the
// kit's text field does: under the field, focused and announced as the first
// problem, cleared once another value is chosen.
import 'package:flutter/material.dart';

import 'form_kit.dart' show FormErrorsScope;
import 'kit/headed_field.dart';
import 'kit/kit_metrics.dart';
import 'me_kit/me_tokens.dart';

/// One value of [T] chosen from [items], with a [hint] while none is and an
/// [error] under the field (or, with [fieldKey], the form's error for it).
class AppDropdownField<T> extends StatelessWidget {
  const AppDropdownField({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint,
    this.error,
    this.fieldKey,
    this.helper,
    this.details,
    this.itemKey,
    this.headingBefore,
    this.help,
    this.isEnabled,
    this.validator,
  });

  /// #4795 -- the problem of the chosen value for an enclosing `Form`'s validation, null when it is fine.
  final FormFieldValidator<T>? validator;

  /// #4795 -- whether a choice can be chosen now; one that cannot is offered greyed, not hidden.
  final bool Function(T value)? isEnabled;

  /// #4662 -- a help symbol at the end of the field, for a choice the guide explains on its own.
  final Widget? help;

  /// #4704 -- a line under the field saying what the choice decides.
  final String? helper;

  /// #4704 -- a description of a choice, under its name in the open menu; the
  /// chosen value shows its name alone.
  final String? Function(T value)? details;

  /// #4704 -- the key of a choice's menu item, for a test or a recording.
  final Key? Function(T value)? itemKey;

  /// What stands over a choice in the open menu, for a list in groups: given for the first of each. It cannot be chosen,
  /// and the closed field does not show it.
  final Widget? Function(T value)? headingBefore;

  /// The key of the form's error this field shows ([FormErrorsScope]).
  final String? fieldKey;

  final String label;
  final T? value;
  final String? hint;
  final String? error;

  /// The choices, each as its value and the text shown for it.
  final List<(T, String)> items;
  final ValueChanged<T?>? onChanged;

  /// Whether every choice has a text: a blank row cannot be told from the next one. Checked where asserts run.
  bool get _everyChoiceSaysSomething => items.every((item) => item.$2.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    assert(_everyChoiceSaysSomething, 'the choices of "$label" hold one without a text');
    final scope = fieldKey == null ? null : FormErrorsScope.maybeOf(context);
    final shown = error ?? scope?.errors[fieldKey];
    final change = onChanged;
    final describe = details;
    final headed = HeadedField.of(context);
    return HeadedField.named(context, label: label, child: DropdownButtonFormField<T>(
      isExpanded: true,
      // in Me the value is written as in every other field of it; elsewhere as the platform does
      style: Theme.of(context).extension<MeTokens>() == null ? null : Theme.of(context).textTheme.bodyLarge,
      initialValue: value,
      focusNode: fieldKey == null ? null : scope?.focusNodeFor?.call(fieldKey!),
      decoration: InputDecoration(
        labelText: headed ? null : label,
        isDense: headed ? true : null,
        contentPadding: headed ? HeadedField.padding : null,
        errorText: shown,
        errorMaxLines: 4,
        helperText: helper,
        helperMaxLines: KitMetrics.helpLines,
        suffixIcon: headed ? null : help,
      ),
      hint: hint == null ? null : Text(hint!),
      validator: validator,
      // one for each row of the menu, a heading's among them
      selectedItemBuilder: describe == null && headingBefore == null
          ? null
          : (context) => [
              for (final (v, text) in items) ...[
                if (headingBefore?.call(v) != null) const SizedBox.shrink(),
                Text(text, overflow: TextOverflow.ellipsis),
              ],
            ],
      items: [
        for (final (v, text) in items) ...[
          if (headingBefore?.call(v) case final heading?) DropdownMenuItem<T>(enabled: false, child: heading),
          DropdownMenuItem<T>(
            value: v,
            enabled: isEnabled?.call(v) ?? true,
            child: switch (describe?.call(v)) {
              final about? when about.isNotEmpty => Column(
                key: itemKey?.call(v),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(text),
                  Text(about, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
              _ => Text(text, key: itemKey?.call(v), overflow: TextOverflow.ellipsis),
            },
          ),
        ],
      ],
      onChanged: change == null
          ? null
          : (v) {
              if (scope != null && shown != null && error == null) scope.onEdit(fieldKey!);
              change(v);
            },
    ));
  }
}

/// #4795 -- a short choice without a field around it: the picker of a bar, a
/// toolbar or the end of a row, where the line it stands on names it. No
/// label, no underline; [semanticLabel] names it for a screen reader. A
/// choice that equals the current [value] is not answered again.
class AppCompactDropdown<T> extends StatelessWidget {
  const AppCompactDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.itemKey,
    this.semanticLabel,
    this.expanded = false,
  });

  final T value;

  /// The choices, each as its value and the text shown for it.
  final List<(T, String)> items;

  /// Null shows the picker disabled.
  final ValueChanged<T>? onChanged;

  /// The key of a choice's menu item, for a test or a recording.
  final Key? Function(T value)? itemKey;
  final String? semanticLabel;

  /// Fills the width it is given (a column), the text cut short at its end.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final picker = DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        items: [
          for (final (v, text) in items)
            DropdownMenuItem<T>(
              value: v,
              child: Text(text, key: itemKey?.call(v), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: change == null
            ? null
            : (v) {
                if (v is T && v != value) change(v);
              },
      ),
    );
    // as wide as its longest choice, and no wider than the room there is: with large text it is cut, not run over
    final sized = expanded ? picker : IntrinsicWidth(child: picker);
    final label = semanticLabel;
    return label == null ? sized : Semantics(label: label, child: sized);
  }
}
