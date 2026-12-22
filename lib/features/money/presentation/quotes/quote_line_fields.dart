// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the quote editor asks of each line beside what every document's line asks: the day it is wanted by, and where its
// goods go.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart' show FormGap;
import '../../domain/document_handover.dart';
import '../standalone/line_wanted_field.dart';
import '../standalone/standalone_line_form.dart';
import '../widgets/line_address_field.dart';

/// The quote's own fields of the line [line], which stands at [index] in the form.
class QuoteLineFields extends StatelessWidget {
  const QuoteLineFields({
    super.key,
    required this.index,
    required this.line,
    required this.workspaceId,
    required this.quote,
    required this.locked,
    required this.onChanged,
  });

  final int index;
  final StandaloneLineForm line;
  final String workspaceId;

  /// What the line takes from its quote as the form stands: its customer, the day it is wanted by and how its goods change
  /// hands.
  final ({String? subjectId, DateTime? wantedOn, DocumentHandover handover}) quote;

  /// While a save runs nothing changes.
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LineWantedField(
        key: ValueKey('quote-line-$index-wanted-by'),
        line: line,
        fieldKey: 'quote-line-$index-wanted-by-field',
        documentDay: quote.wantedOn,
        lockedReason: context.l10n.quoteLineDateSetByQuote,
        locked: locked,
        onChanged: onChanged,
      ),
      if (line.itemId != null) ...[
        const FormGap(),
        LineAddressField(
          key: ValueKey('quote-line-$index-address-field'),
          index: index,
          line: line,
          workspaceId: workspaceId,
          document: (subjectId: quote.subjectId, handover: quote.handover),
          locked: locked,
          onChanged: onChanged,
        ),
      ],
    ],
  );
}
