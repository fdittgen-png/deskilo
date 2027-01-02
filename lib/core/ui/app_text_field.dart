// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form kit's text field (exported by form_kit.dart). #4795 slice 10 -- its
// own file, and what the raw fields still set by hand: a [AppTextField.validator]
// for a field inside a `Form`, a trailing [AppTextField.action] beside the help
// dot, the alignment, the dense look, a text's own face, the bare line edited
// in place and no spelling help for a secret or a code.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import 'form_kit.dart' show FormErrorsScope;
import 'kit/headed_field.dart';
import 'kit/kit_metrics.dart';

/// One text field of a form, styled by the theme.
///
/// [error] is shown under the field; without one, a field with a
/// [fieldKey] shows the enclosing form's error for that key
/// ([FormErrorsScope]). [help] (usually a `HelpDot`) sits at the end of
/// the field. E-mail, name, phone and address fields pass [autofillHints].
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.fieldKey,
    this.helper,
    this.error,
    this.suffixText,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.maxLines = 1,
    this.maxLength,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.help,
    this.readOnly = false,
    this.onTap,
    this.hint,
    this.prefixIcon,
    this.filled = false,
    this.focusNode,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.minLines,
    this.counter = true,
    this.validator,
    this.onSaved,
    this.action,
    this.textAlign = TextAlign.start,
    this.dense = false,
    this.autocorrect = true,
    this.style,
    this.bare = false,
    this.prefixText,
    this.buttonHeight = false,
  });

  final TextEditingController controller;
  final String label;

  /// The key this field's problems are reported under in [FieldErrors].
  final String? fieldKey;
  final String? helper, error, suffixText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final int? maxLines;
  final int? maxLength;
  final bool obscureText, autofocus, enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? help;

  /// A field that only opens something (a search that leads to another
  /// screen): it shows [hint] and a [prefixIcon], and [onTap] is the way on.
  final bool readOnly, filled;
  final VoidCallback? onTap;
  final String? hint;
  final Widget? prefixIcon;
  /// For a field a composite control owns (the master-data lookup).
  final FocusNode? focusNode;

  /// What the field lets through (digits only for a count).
  final List<TextInputFormatter>? inputFormatters;

  /// #4648 -- capitals for a code typed in capitals (an IBAN, a BIC).
  final TextCapitalization textCapitalization;

  /// #4662 -- the lines a field starts with when it may grow to [maxLines].
  final int? minLines;

  /// Whether a field with a [maxLength] counts its characters once the text nears it ([counterFrom]); false where the
  /// cap is a safety net that says nothing even then.
  final bool counter;

  /// The share of [maxLength], in percent, from which the count shows: before it, the count tells nobody anything.
  static const int counterFrom = 90;

  /// #4795 -- the check of a field inside a `Form` whose screen validates the form as a whole; null for every other
  /// field (a form sheet checks through [fieldKey]).
  final FormFieldValidator<String>? validator;

  /// Called when the enclosing `Form` is saved (a form sheet saves its form
  /// before it checks it): where a field that holds more than its text, such
  /// as the master-data lookup, takes what was typed.
  final FormFieldSetter<String>? onSaved;

  /// #4795 -- a button at the end of the field (show the password, read the tag), before the [help] dot.
  final Widget? action;

  /// #4795 -- right-aligned for a number in a table row, centred for a PIN.
  final TextAlign textAlign;

  /// #4795 -- the compact look of a field in a row of other controls.
  final bool dense;

  /// #4795 -- false for a secret, a code or a key: no spelling help, no suggestions.
  final bool autocorrect;

  /// #4795 -- the text's own face where it is edited in place (a template's fixed-width text, a report line's
  /// typography); null for the theme's.
  final TextStyle? style;

  /// #4795 -- no border and no label room: a line edited where it stands on a canvas.
  final bool bare;

  /// Whether the field is as high as one with a button in it, for the fields that stand over or under such a field: in a
  /// browser on a computer a field without a button is lower.
  final bool buttonHeight;

  /// #4795 -- a fixed start the value always has (`text.`).
  final String? prefixText;

  Widget? get _suffix => switch ((action, help)) {
    (final a?, final h?) => Row(mainAxisSize: MainAxisSize.min, children: [a, h]),
    (final a?, null) => a,
    (null, final h) => h,
  };

  /// The count under the field, or null while the text is far from its limit. The text field asks for it at every
  /// change of its text, typed or not.
  static Widget? _count(
    BuildContext context, {
    required int currentLength,
    required int? maxLength,
    required bool isFocused,
  }) {
    if (maxLength == null || currentLength * 100 < maxLength * counterFrom) return null;
    return Text(
      '$currentLength/$maxLength',
      style: Theme.of(context).textTheme.bodySmall,
      semanticsLabel: MaterialLocalizations.of(context).remainingTextFieldCharacterCount(maxLength - currentLength),
    );
  }

  InputDecoration _decoration(String? shown, {bool headed = false}) => InputDecoration(
    labelText: label.isEmpty || headed ? null : label,
    hintText: hint,
    hintMaxLines: 2,
    prefixIcon: prefixIcon,
    prefixText: prefixText,
    filled: filled ? true : null,
    isDense: dense || bare || headed ? true : null,
    contentPadding: headed ? HeadedField.padding : null,
    border: bare ? InputBorder.none : null,
    helperText: helper,
    helperMaxLines: KitMetrics.helpLines,
    errorText: shown,
    errorMaxLines: 3,
    counterText: counter ? null : '',
    suffixText: suffixText,
    suffixIcon: _suffix ?? (buttonHeight ? const SizedBox.shrink() : null),
    suffixIconConstraints: buttonHeight ? const BoxConstraints(minHeight: KitMetrics.minTarget) : null,
  );

  @override
  Widget build(BuildContext context) {
    final scope = fieldKey == null ? null : FormErrorsScope.maybeOf(context);
    final shown = error ?? scope?.errors[fieldKey];
    void changed(String value) {
      if (scope != null && shown != null && error == null) {
        scope.onEdit(fieldKey!);
      }
      onChanged?.call(value);
    }

    final node = focusNode ?? (fieldKey == null ? null : scope?.focusNodeFor?.call(fieldKey!));
    final check = validator;
    if (check != null || onSaved != null) {
      return TextFormField(
        controller: controller,
        readOnly: readOnly,
        onTap: onTap,
        focusNode: node,
        enabled: enabled,
        autofocus: autofocus,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: autocorrect,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        textCapitalization: textCapitalization,
        textInputAction: textInputAction,
        textAlign: textAlign,
        style: style,
        autofillHints: autofillHints,
        maxLines: obscureText ? 1 : maxLines,
        minLines: obscureText ? null : minLines,
        maxLength: maxLength,
        buildCounter: _count,
        validator: check,
        onSaved: onSaved,
        onChanged: changed,
        onFieldSubmitted: onSubmitted,
        decoration: _decoration(shown),
      );
    }
    return HeadedField.named(context, label: label, child: TextField(
      controller: controller,
      readOnly: readOnly,
      onTap: onTap,
      focusNode: node,
      enabled: enabled,
      autofocus: autofocus,
      obscureText: obscureText,
      autocorrect: autocorrect,
      enableSuggestions: autocorrect,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction,
      textAlign: textAlign,
      style: style,
      autofillHints: autofillHints,
      maxLines: obscureText ? 1 : maxLines,
      minLines: obscureText ? null : minLines,
      maxLength: maxLength,
      buildCounter: _count,
      onChanged: changed,
      onSubmitted: onSubmitted,
      decoration: _decoration(shown, headed: HeadedField.of(context)),
    ));
  }
}
