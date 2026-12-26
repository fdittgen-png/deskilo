// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A dropdown whose last choice makes a new record: a person who does not find the customer, the supplier or the category
// they need makes it from the list they are looking at, and the form behind it keeps what was typed.
import 'dart:async';

import 'package:flutter/material.dart';

import 'dropdown_field.dart';

/// Another kind of new record a list can end with: its words, its key, and what opens its form.
typedef SecondNew = ({String label, Key key, Future<void> Function() onNew});

/// [AppDropdownField] over ids, with [newLabel] as its last choice when [onNew] is given.
class DropdownWithNew extends StatefulWidget {
  const DropdownWithNew({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    required this.newLabel,
    this.onNew,
    this.second,
    this.fieldKey,
    this.helper,
    this.help,
    this.dropdownKey,
    this.newKey,
  });

  final String label;

  /// The records offered, each as its id and its name.
  final List<(String, String)> items;
  final String? value;

  /// The id chosen among [items]; null greys the field.
  final ValueChanged<String?>? onChanged;

  /// The words of the last choice.
  final String newLabel;

  /// Opens the form of a new record and hands the one it made to the caller; null leaves the choice out.
  final Future<void> Function()? onNew;

  /// A second kind of new record, after the first; null where there is one kind only.
  final SecondNew? second;

  /// The key of the form's error this field shows.
  final String? fieldKey;
  final String? helper;

  /// A help symbol at the end of the field, for a choice the guide explains on its own.
  final Widget? help;
  final Key? dropdownKey;

  /// The key of the last choice.
  final Key? newKey;

  @override
  State<DropdownWithNew> createState() => _DropdownWithNewState();
}

class _DropdownWithNewState extends State<DropdownWithNew> {
  /// The values of the choices that make a record: no record has them as its id.
  static const _new = '+new', _second = '+second';

  /// Counts the times a new record was asked for. The menu keeps the row a person tapped, so the field is built again
  /// and shows its record, not the words of the last choice.
  int _asked = 0;

  /// Hands a record's id on, or opens the form of a new one.
  void _choose(String? id) {
    if (id != _new && id != _second) return widget.onChanged?.call(id);
    setState(() => _asked++);
    unawaited((id == _new ? widget.onNew : widget.second?.onNew)?.call());
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey(_asked),
    child: AppDropdownField<String>(
      key: widget.dropdownKey,
      fieldKey: widget.fieldKey,
      label: widget.label,
      value: widget.value,
      helper: widget.helper,
      help: widget.help,
      itemKey: (id) => switch (id) {
        _new => widget.newKey,
        _second => widget.second?.key,
        _ => null,
      },
      items: [
        ...widget.items,
        if (widget.onNew != null) (_new, widget.newLabel),
        if (widget.second case final second?) (_second, second.label),
      ],
      onChanged: widget.onChanged == null ? null : _choose,
    ),
  );
}
