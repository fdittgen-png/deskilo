// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_date_picker.dart';

/// A date to pick, shown under its label; [onPicked] hears the choice.
class LeaseDateButton extends StatelessWidget {
  const LeaseDateButton({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onPicked,
    required this.first,
    required this.last,
    this.opensAt,
    super.key,
  });

  /// The key of the button, for the person recording the screen.
  final String fieldKey;
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPicked;
  final DateTime first;
  final DateTime last;

  /// The day the calendar opens on while nothing is picked; [first] when null. A range that begins decades back needs
  /// it, or the person starts a lifetime away from the date they came for.
  final DateTime? opensAt;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: ValueKey(fieldKey),
      onPressed: () async {
        final d = await showAppDatePicker(
          context: context,
          initialDate: value ?? opensAt ?? first,
          firstDate: first,
          lastDate: last,
        );
        if (d == null || !context.mounted) return;
        TaskSession.maybeOf(context)?.markChanged();
        onPicked(d);
      },
      child: Text(
        context.l10n.labelWithValue(label, value == null ? '–' : appFormatOf(context).dates(DateShape.date).format(value!)),
      ),
    );
  }
}
