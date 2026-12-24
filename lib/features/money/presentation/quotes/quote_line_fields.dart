// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the quote editor asks of a line that sells an item, beside what every document's line asks: where its goods go.
import 'package:flutter/material.dart';

import '../../domain/document_handover.dart';
import '../standalone/standalone_line_form.dart';
import '../widgets/line_address_field.dart';

/// The quote's own field of the line [line], which sells an item and stands at [index] in the form.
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

  /// What the line takes from its quote as the form stands: its customer and how its goods change hands.
  final ({String? subjectId, DocumentHandover handover}) quote;

  /// While a save runs nothing changes.
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => LineAddressField(
    key: ValueKey('quote-line-$index-address-field'),
    index: index,
    line: line,
    workspaceId: workspaceId,
    document: (subjectId: quote.subjectId, handover: quote.handover),
    locked: locked,
    onChanged: onChanged,
  );
}
