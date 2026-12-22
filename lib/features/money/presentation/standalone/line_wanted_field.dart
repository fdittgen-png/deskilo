// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day one line of a quote or an order is wanted by, as a field of its editor. The document's own day replaces its
// lines' days; the server applies that rule, and the field shows it: locked on the document's day, with the reason.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import 'standalone_line_form.dart' show StandaloneLineForm;

/// The day one line of a document's editor is wanted by. While the document's own [documentDay] is set the line takes
/// it: the field shows that day, is locked and says why with [lockedReason].
class LineWantedField extends StatelessWidget {
  const LineWantedField({
    super.key,
    required this.line,
    required this.fieldKey,
    required this.documentDay,
    required this.lockedReason,
    required this.locked,
    required this.onChanged,
  });

  final StandaloneLineForm line;

  /// The key of the date field itself, which a test or a task recording drives.
  final String fieldKey;

  /// The day of the whole document; null: the line has its own.
  final DateTime? documentDay;

  /// Why the field is locked while [documentDay] is set, in the words of the document's kind.
  final String lockedReason;

  /// Whether the whole form is locked, as during a save.
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final fromDocument = documentDay != null;
    return AppDateField(
      key: ValueKey(fieldKey),
      label: context.l10n.orderFieldRequestedOn,
      value: documentDay ?? line.requestedOn,
      enabled: !locked && !fromDocument,
      helper: fromDocument ? lockedReason : null,
      onChanged: (d) {
        line.requestedOn = d.date;
        onChanged();
      },
    );
  }
}
