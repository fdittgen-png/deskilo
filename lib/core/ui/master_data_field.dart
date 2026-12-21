// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3563 -- a form field that names master data (a country, a currency) offers
// the valid values; nobody guesses a code. The master data is global, set by
// the platform owner, never by a workspace owner: the options come from the
// app's catalogues, the field only picks among them.
//
// The field keeps the CODE in [controller], so every form that read a text
// field keeps reading the code: a pick stores the code, a typed or pasted
// code (or a name) that names an option is stored as its code, anything else
// is stored as typed and is NOT valid -- the field shows its error and the
// form's own validation refuses it on submit. A value that arrives already
// stored and outside the catalogue is shown with its error, never cleared.
//
// A typed value is taken when the field is left, and also when the form
// saves or validates while the field still has the focus: tapping Save does
// not move the focus on a phone, so the form's own save path settles it.
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import '../text/collation.dart';
import 'adaptive/task_surface.dart';
import 'form_kit.dart';

/// One valid value: its code and its name in the reader's language.
class MasterDataOption {
  const MasterDataOption({required this.code, required this.name});

  final String code;
  final String name;

  /// "France · FR".
  String get label => name == code ? code : '$name · $code';
}

/// The option [text] names: its code, its name or its label, ignoring case and
/// accents; null when it names none.
@visibleForTesting
MasterDataOption? optionNamed(Iterable<MasterDataOption> options, String text) {
  final t = foldForSearch(text.trim());
  if (t.isEmpty) return null;
  for (final o in options) {
    if (foldForSearch(o.code) == t ||
        foldForSearch(o.name) == t ||
        foldForSearch(o.label) == t) {
      return o;
    }
  }
  return null;
}

/// The options whose name or code contains [query] (all of them when empty).
@visibleForTesting
List<MasterDataOption> optionsMatching(
  Iterable<MasterDataOption> options,
  String query,
) {
  final q = foldForSearch(query.trim());
  return [
    for (final o in options)
      if (q.isEmpty ||
          foldForSearch(o.name).contains(q) ||
          foldForSearch(o.code).contains(q))
        o,
  ];
}

/// The text field with a searchable list of [options] under it.
class MasterDataField extends StatefulWidget {
  const MasterDataField({
    super.key,
    required this.controller,
    required this.label,
    required this.options,
    this.fieldKey,
    this.textKey,
    this.focusNode,
    this.helper,
    this.error,
    this.enabled = true,
    this.onChanged,
    this.onPicked,
  });

  /// The key of the text field inside (the one tests and the recorder drive).
  final Key? textKey;

  /// An outside focus node (a screen that moves focus to the field).
  final FocusNode? focusNode;

  /// Holds the code (or what was typed when it names no option).
  final TextEditingController controller;
  final String label;
  final List<MasterDataOption> options;
  final String? fieldKey;
  final String? helper;
  final String? error;
  final bool enabled;

  /// Called on every edit with the code the field now holds: an option's
  /// code, or the trimmed text when it names none.
  final ValueChanged<String>? onChanged;

  /// Called once the person has settled on an option: picked from the list,
  /// or the field left holding a code or name that names one. Never called
  /// for a partial or unknown text, and not again for the code already
  /// settled. A form that acts on a choice (re-defaults other fields, asks
  /// for a confirmation) listens here rather than to [onChanged], so typing
  /// "de" on the way to "Denmark" does not choose Germany. A form that
  /// declines the choice writes the previous code back into [controller];
  /// the field then shows it again.
  final ValueChanged<String>? onPicked;

  @override
  State<MasterDataField> createState() => _MasterDataFieldState();
}

class _MasterDataFieldState extends State<MasterDataField> {
  late final TextEditingController _text = TextEditingController(
    text: _shown(widget.controller.text),
  );
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  /// The code last reported to [MasterDataField.onPicked], or written into
  /// the controller by the form; a pick of the same code is not reported.
  // Assigned in initState, not lazily: a lazy first read inside [_settle]
  // would see the code just written and report nothing.
  late String _settled;

  /// True while this field writes the controller itself, so [_codeChanged]
  /// can tell the person's edit from the form's.
  bool _writing = false;

  /// True once the form has checked the field ([_settleTyped]) and the
  /// person has not typed since: a text that names no option shows its
  /// error even while the field keeps the focus.
  bool _checked = false;

  String _shown(String code) =>
      optionNamed(widget.options, code)?.label ?? code;

  @override
  void initState() {
    super.initState();
    _settled = widget.controller.text;
    widget.controller.addListener(_codeChanged);
    _focus.addListener(_focusChanged);
  }

  /// Leaving the field settles a typed code or name that names an option.
  void _focusChanged() {
    final option = optionNamed(widget.options, widget.controller.text);
    if (!_focus.hasFocus && option != null) _settle(option.code);
    if (mounted) setState(() {});
  }

  /// The form saves or validates (see [AppTextField.validator] and
  /// [AppTextField.onSaved]): what the person typed is taken as if they had
  /// left the field, so a value typed and not yet left is not lost when Save
  /// is tapped without moving the focus. Never refuses: the form's own rules
  /// decide what is saved, and the field shows its own error.
  String? _settleTyped() {
    final option = optionNamed(widget.options, widget.controller.text);
    if (option != null) _settle(option.code);
    if (mounted && !_checked) setState(() => _checked = true);
    return null;
  }

  /// Reports [code] to [MasterDataField.onPicked] unless it is the code
  /// already settled.
  void _settle(String code) {
    if (code == _settled) return;
    _settled = code;
    widget.onPicked?.call(code);
  }

  /// Writes [code] into the form's controller as this field's own edit.
  void _write(String code) {
    if (widget.controller.text == code) return;
    _writing = true;
    try {
      widget.controller.text = code;
    } finally {
      _writing = false;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_codeChanged);
    _focus.removeListener(_focusChanged);
    _text.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  /// The form wrote a code (a lookup result, a reset, a declined pick):
  /// show its label. While the person types, the text stays theirs, unless
  /// it names an option other than the code the form now holds: the form
  /// has overruled that option (a declined pick), and the field shows the
  /// form's code instead.
  void _codeChanged() {
    if (_writing) return;
    _settled = widget.controller.text;
    final option = optionNamed(widget.options, widget.controller.text);
    final shown = option?.label ?? widget.controller.text;
    final typedOption = optionNamed(widget.options, _text.text);
    final overruled =
        typedOption != null && typedOption.code != widget.controller.text;
    if ((!_focus.hasFocus || overruled) && _text.text != shown) {
      _text.text = shown;
      if (mounted) setState(() {});
    }
  }

  /// The person typed or pasted: the code when it names an option.
  void _typed(String text) {
    final option = optionNamed(widget.options, text);
    final code = option?.code ?? text.trim();
    _write(code);
    widget.onChanged?.call(code);
    setState(() => _checked = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final code = widget.controller.text.trim();
    // While the person is still typing, a partial text that some option
    // contains is not yet an error; once the field is left or the form has
    // checked it, or when nothing contains it, a value that names no option
    // is.
    final unknown =
        code.isNotEmpty &&
        optionNamed(widget.options, code) == null &&
        (!_focus.hasFocus ||
            _checked ||
            optionsMatching(widget.options, _text.text).isEmpty);
    return RawAutocomplete<MasterDataOption>(
      textEditingController: _text,
      focusNode: _focus,
      displayStringForOption: (o) => o.label,
      optionsBuilder: (value) => optionsMatching(widget.options, value.text),
      onSelected: (o) {
        TaskSession.maybeOf(context)?.markChanged();
        _write(o.code);
        widget.onChanged?.call(o.code);
        // A form that listens for a settled pick may answer it with a
        // dialog; focus coming back from it would open the list of the
        // option just picked again, over the fields below. The pick is
        // done, so the field lets the focus go first.
        if (widget.onPicked != null) _focus.unfocus();
        _settle(o.code);
        setState(() {});
      },
      fieldViewBuilder: (context, textController, focusNode, onSubmit) =>
          AppTextField(
            key: widget.textKey,
            controller: textController,
            focusNode: focusNode,
            label: widget.label,
            fieldKey: widget.fieldKey,
            helper: widget.helper ?? l10n.masterDataSearchHint,
            error: widget.error ?? (unknown ? l10n.masterDataUnknownCode : null),
            enabled: widget.enabled,
            onChanged: _typed,
            // The enclosing form's validation (a screen's Form) and its save
            // (a form sheet) both settle the text, whichever the form runs.
            validator: (_) => _settleTyped(),
            onSaved: (_) => _settleTyped(),
          ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: AlignmentDirectional.topStart,
        child: Material(
          elevation: 4,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280, maxWidth: 480),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    key: ValueKey<String>('master-data-option-${o.code}'),
                    title: Text(o.label),
                    onTap: () => onSelected(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
