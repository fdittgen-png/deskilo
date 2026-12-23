// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A field of the rent-out form whose value is picked, not typed: a place out of the list, a time on the clock.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';

/// The field [label] showing [text]; a tap on it asks for another value. The problem the form reports under [fieldKey] is
/// said below it.
class PickedField extends StatelessWidget {
  const PickedField({
    required this.controlKey,
    required this.label,
    required this.text,
    required this.icon,
    required this.onPick,
    this.fieldKey,
    super.key,
  });

  /// The name of the control, for a recording and a test.
  final String controlKey;
  final String label;
  final String text;
  final IconData icon;
  final VoidCallback onPick;

  /// The key the form reports this field's problem under.
  final String? fieldKey;

  // content-fit: a problem is a sentence, whole also on a phone with large text
  static const _problemLines = 4;

  @override
  Widget build(BuildContext context) {
    final scope = FormErrorsScope.maybeOf(context);
    final key = fieldKey;
    final problem = key == null ? null : scope?.errors[key];
    return Semantics(
      button: true,
      label: [context.l10n.labelWithValue(label, text), ?problem].join('. '),
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey(controlKey),
        focusNode: key == null ? null : scope?.focusNodeFor?.call(key),
        onTap: () {
          if (key != null) scope?.onEdit(key);
          onPick();
        },
        child: InputDecorator(
          isEmpty: text.isEmpty,
          decoration: InputDecoration(
            labelText: label,
            errorText: problem,
            errorMaxLines: _problemLines,
            suffixIcon: Icon(icon),
          ),
          child: Text(text),
        ),
      ),
    );
  }
}
