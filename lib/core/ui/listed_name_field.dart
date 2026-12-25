// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A name chosen from the names a business uses already, or a new one: the kind of a room, the level of a class. The form
// holds the name in a text controller, so what is saved is a text as before.
import 'package:flutter/material.dart';

import 'ask_text_dialog.dart';
import 'dropdown_new_item.dart';

/// Whether [a] and [b] are one name, letter case and blanks at the ends aside.
bool sameListedName(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

/// The choice among [names], none of them, or a new one, kept in [controller].
class ListedNameField extends StatelessWidget {
  const ListedNameField({
    super.key,
    required this.label,
    required this.controller,
    required this.names,
    required this.noneLabel,
    required this.newLabel,
    required this.maxLength,
    this.fieldKey,
    this.helper,
    this.dropdownKey,
    this.newKey,
  });

  final String label;

  /// The name chosen; empty for none. It is written only by a choice, never by showing the field.
  final TextEditingController controller;

  /// The names in use, in the order they are offered.
  final List<String> names;

  /// The words of the first choice, which is no name.
  final String noneLabel;

  /// The words of the last choice, and the title of the question for a new name.
  final String newLabel;
  final int maxLength;
  final String? fieldKey;
  final String? helper;
  final Key? dropdownKey;
  final Key? newKey;

  /// The name in use that [name] is; null when it is a new one.
  String? _listed(String name) => names.where((n) => sameListedName(n, name)).firstOrNull;

  /// Asks for a new name; one that is in use already is taken as it is written there.
  Future<void> _new(BuildContext context) async {
    final name = await askText(context, title: newLabel, label: label, maxLength: maxLength);
    if (name != null && context.mounted) controller.text = _listed(name) ?? name;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) {
      final held = value.text.trim();
      final listed = held.isEmpty ? '' : _listed(held);
      return DropdownWithNew(
        dropdownKey: dropdownKey,
        newKey: newKey,
        fieldKey: fieldKey,
        label: label,
        helper: helper,
        value: listed ?? held,
        items: [('', noneLabel), for (final n in names) (n, n), if (listed == null) (held, held)],
        newLabel: newLabel,
        onNew: () => _new(context),
        onChanged: (name) => controller.text = name ?? '',
      );
    },
  );
}
