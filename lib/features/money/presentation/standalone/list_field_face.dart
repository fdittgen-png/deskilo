// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The closed field of a choice whose list opens as a task of its own, with a search in it.
import 'package:flutter/material.dart';

/// The closed field: a labelled box that opens the list, by tap or by keyboard.
class ListFieldFace extends StatelessWidget {
  const ListFieldFace({super.key, required this.label, required this.hint, required this.text, required this.onTap, this.error, this.helper});

  final String label;
  final String hint;
  final String? text;
  final VoidCallback? onTap;

  /// What is wrong with the choice; null when nothing is.
  final String? error;

  /// What is to be known of the choice; null for nothing.
  final String? helper;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: InkWell(
      // recorder-key-exempt: the field around it carries the key
      onTap: onTap,
      child: InputDecorator(
        isEmpty: text == null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
          helperText: helper,
          enabled: onTap != null,
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: text == null ? null : Text(text!, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}
