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
//
// From the keyboard, the arrows move the mark in the open list, Tab and Enter
// take the marked entry and go on to the next field, Escape closes the list
// and keeps the text. Nothing is marked until the person types or presses an
// arrow, so walking through a form with Tab never fills an empty field.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/context_l10n.dart';
import '../text/collation.dart';
import 'adaptive/task_surface.dart';
import 'composer_send_keys.dart';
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

/// The options whose name or code contains [query], the likeliest first: the
/// one with that exact code, those whose name begins with it, those with a
/// word that begins with it, the rest; by name inside each group. All of
/// them, as given, when [query] is empty.
@visibleForTesting
List<MasterDataOption> optionsMatching(
  Iterable<MasterDataOption> options,
  String query,
) {
  final q = foldForSearch(query.trim());
  if (q.isEmpty) return [...options];
  final wordStart = RegExp('[^\\p{L}\\p{N}]${RegExp.escape(q)}', unicode: true);
  final groups = [for (var i = 0; i < 4; i++) <MasterDataOption>[]];
  for (final o in options) {
    final name = foldForSearch(o.name);
    final code = foldForSearch(o.code);
    if (code == q) {
      groups[0].add(o);
    } else if (name.startsWith(q)) {
      groups[1].add(o);
    } else if (wordStart.hasMatch(name)) {
      groups[2].add(o);
    } else if (name.contains(q) || code.contains(q)) {
      groups[3].add(o);
    }
  }
  return [
    for (final group in groups)
      ...group..sort((a, b) => compareNames(a.name, b.name)),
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
    this.onSettled,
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

  /// Called with what the field holds each time it comes to rest on another
  /// value: an entry taken, the field left, the form saved, or a code the form
  /// itself wrote. Unlike [onPicked] it also reports a text that names no
  /// option, and '' once the field is emptied; never what is still being
  /// typed. What a form draws below the field follows this one, so it does not
  /// move under the person's hands.
  final ValueChanged<String>? onSettled;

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

  /// The value last reported to [MasterDataField.onSettled], or the one the
  /// field opened with.
  late String _rested;

  /// True once the person typed or pressed an arrow since the field got the
  /// focus: an entry of the list is marked, and Tab and Enter take it.
  bool _marking = false;

  /// True while a key, not a touch, takes the marked entry.
  bool _byKey = false;

  /// On the list of offers: it has a context while the list is open.
  final _listKey = GlobalKey();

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
    _rested = _settled.trim();
    widget.controller.addListener(_codeChanged);
    _focus.addListener(_focusChanged);
  }

  /// Leaving the field settles a typed code or name that names an option.
  void _focusChanged() {
    final option = optionNamed(widget.options, widget.controller.text);
    _marking = false;
    if (!_focus.hasFocus) {
      if (option != null) _settle(option.code);
      _rest();
    }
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
    _rest();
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

  /// Reports what the field holds to [MasterDataField.onSettled] unless it is
  /// what was reported last.
  void _rest() {
    final value = widget.controller.text.trim();
    if (value == _rested) return;
    _rested = value;
    widget.onSettled?.call(value);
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
    _rest();
  }

  /// The person typed or pasted: the code when it names an option.
  void _typed(String text) {
    final option = optionNamed(widget.options, text);
    final code = option?.code ?? text.trim();
    _write(code);
    widget.onChanged?.call(code);
    // The mark starts again from the likeliest entry of the new list.
    _marking = code.isNotEmpty;
    _markFirst();
    setState(() => _checked = false);
  }

  /// Marks the first entry, opening the list; false when nothing is offered.
  bool _markFirst() {
    final field = _focus.context;
    if (field == null) return false;
    const intent = AutocompleteFirstOptionIntent();
    final action = Actions.maybeFind<AutocompleteFirstOptionIntent>(field);
    if (action == null || !action.isEnabled(intent)) return false;
    Actions.invoke(field, intent);
    return true;
  }

  /// The keys of the open list; [take] picks its marked entry. Every other
  /// key, and each of these when it has nothing to do here, goes on to the
  /// field and the form: Shift+Tab moves back, Enter submits a short form.
  KeyEventResult _onKey(KeyEvent event, VoidCallback take) {
    final keys = HardwareKeyboard.instance;
    if (event is! KeyDownEvent || keys.isShiftPressed || keys.isAltPressed || isComposingText(_text.value)) {
      return KeyEventResult.ignored;
    }
    final done = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown ||
      LogicalKeyboardKey.arrowUp ||
      LogicalKeyboardKey.pageDown ||
      LogicalKeyboardKey.pageUp => _startMarking(),
      LogicalKeyboardKey.escape => _closeList(),
      LogicalKeyboardKey.tab ||
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter => !keys.isControlPressed && !keys.isMetaPressed && _takeMarked(take),
      _ => false,
    };
    return done ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// The first arrow marks the first entry; the next ones move the mark.
  bool _startMarking() {
    if (_marking || !_markFirst()) return false;
    setState(() => _marking = true);
    return true;
  }

  /// Closes the open list and keeps the text; a second Escape is the form's.
  bool _closeList() {
    final field = _focus.context;
    if (field == null || _listKey.currentContext == null) return false;
    Actions.invoke(field, const DismissIntent());
    setState(() => _marking = false);
    return true;
  }

  /// Takes the marked entry with [take]; false when none is marked.
  bool _takeMarked(VoidCallback take) {
    if (!_marking) return false;
    _byKey = true;
    take();
    // [_take] puts it back: still set, the list held nothing to take.
    final taken = !_byKey;
    _byKey = false;
    return taken;
  }

  /// The person took [option], with a key or by touch.
  void _take(MasterDataOption option) {
    final byKey = _byKey;
    _byKey = false;
    _marking = false;
    TaskSession.maybeOf(context)?.markChanged();
    _write(option.code);
    widget.onChanged?.call(option.code);
    // A form that listens for a settled pick may answer it with a
    // dialog; focus coming back from it would open the list of the
    // option just picked again, over the fields below. The pick is
    // done, so the field lets the focus go first.
    if (byKey) {
      _moveOn();
    } else if (widget.onPicked != null) {
      _focus.unfocus();
    }
    _settle(option.code);
    _rest();
    setState(() {});
  }

  /// Gives the focus to the next field: at once, so a dialog the form answers
  /// with returns there, and again after the frame, because the choice may
  /// have brought a field of its own (the region of a country) in between.
  void _moveOn() {
    final scope = _focus.enclosingScope;
    _focus.nextFocus();
    final next = scope?.focusedChild;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || next == null || FocusManager.instance.primaryFocus != next) return;
      _focus
        ..requestFocus()
        ..nextFocus();
    });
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
      onSelected: _take,
      fieldViewBuilder: (context, textController, focusNode, onSubmit) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) => _onKey(event, onSubmit),
        child: AppTextField(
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
      ),
      optionsViewBuilder: (context, onSelected, options) => _OfferList(
        key: _listKey,
        options: options,
        marked: _marking ? AutocompleteHighlightedOption.of(context) : null,
        onSelected: onSelected,
      ),
    );
  }
}

/// The open list under the field.
class _OfferList extends StatefulWidget {
  const _OfferList({
    super.key,
    required this.options,
    required this.marked,
    required this.onSelected,
  });

  final Iterable<MasterDataOption> options;

  /// The place of the entry Tab and Enter take; null while there is none.
  final int? marked;
  final ValueChanged<MasterDataOption> onSelected;

  @override
  State<_OfferList> createState() => _OfferListState();
}

class _OfferListState extends State<_OfferList> {
  final _scroll = ScrollController();

  /// On the marked entry, to keep it in view.
  final _markedKey = GlobalKey();

  @override
  void didUpdateWidget(_OfferList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.marked != null && widget.marked != oldWidget.marked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showMarked());
    }
  }

  /// Scrolls the marked entry into view. One too far away to be built is an
  /// end of the list: every other key moves the mark by a few entries.
  void _showMarked() {
    final marked = widget.marked;
    if (!mounted || marked == null || !_scroll.hasClients) return;
    final entry = _markedKey.currentContext?.findRenderObject();
    if (entry == null) {
      _scroll.jumpTo(marked == 0 ? 0 : _scroll.position.maxScrollExtent);
      return;
    }
    for (final edge in [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
      _scroll.position.ensureVisible(entry, alignmentPolicy: edge);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The mark is for a keyboard; choosing by touch shows none.
    final marked = FocusManager.instance.highlightMode == FocusHighlightMode.traditional ? widget.marked : null;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Material(
        elevation: 4,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280, maxWidth: 480),
          child: ListView(
            controller: _scroll,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final (i, o) in widget.options.indexed)
                KeyedSubtree(
                  key: i == marked ? _markedKey : null,
                  child: ListTile(
                    key: ValueKey<String>('master-data-option-${o.code}'),
                    title: Text(o.label),
                    selected: i == marked,
                    selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
                    selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
                    onTap: () => widget.onSelected(o),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
