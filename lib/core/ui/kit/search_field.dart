// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the search box of a list, a picker or a bar: what every
// screen wrote by hand as a raw text field with a search icon. It is not a form
// field: nothing is saved, the text only narrows what is shown.
import 'package:flutter/material.dart';

/// A search box: the search icon, a [label] or a [hint], and [onChanged] with every keystroke.
///
/// With a [controller] it offers a clear button (keyed [clearKey]) once something is typed; clearing calls
/// [onChanged] with the empty text. [action] is a button at its end (browse, filter). [bare] drops the border for
/// a search that is the title of its bar.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.onChanged,
    this.controller,
    this.label,
    this.hint,
    this.helper,
    this.autofocus = false,
    this.dense = false,
    this.bare = false,
    this.action,
    this.clearKey,
  });

  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final String? label, hint, helper;
  final bool autofocus, dense, bare;
  final Widget? action;
  final Key? clearKey;

  Widget? _end(BuildContext context, TextEditingValue value) {
    final clear = controller == null || value.text.isEmpty
        ? null
        : IconButton(
            key: clearKey,
            tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
            icon: const Icon(Icons.clear),
            onPressed: () {
              controller!.clear();
              onChanged('');
            },
          );
    return switch ((clear, action)) {
      (final c?, final a?) => Row(mainAxisSize: MainAxisSize.min, children: [c, a]),
      (final c?, null) => c,
      (null, final a) => a,
    };
  }

  Widget _field(BuildContext context, TextEditingValue value) => TextField(
    controller: controller,
    autofocus: autofocus,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      isDense: dense ? true : null,
      prefixIcon: bare ? null : const Icon(Icons.search),
      labelText: label,
      hintText: hint,
      helperText: helper,
      border: bare ? InputBorder.none : null,
      suffixIcon: _end(context, value),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final typed = controller;
    if (typed == null) return _field(context, TextEditingValue.empty);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: typed,
      builder: (context, value, _) => _field(context, value),
    );
  }
}
