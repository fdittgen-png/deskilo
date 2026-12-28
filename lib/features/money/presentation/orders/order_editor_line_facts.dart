// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the order editor knows of a line beside its fields.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../standalone/line_facts.dart';
import '../standalone/line_pricing.dart';
import '../standalone/standalone_line_form.dart' show StandaloneLineForm;
import 'order_dates_parts.dart';
import 'order_editor_form.dart';
import 'order_text.dart';

/// The facts of [line] in [form]: the quote line it came from, matched by the line's identity, so a line keeps naming it
/// however it is renumbered or moved, the day the seller promised to ship it (its day wanted is in its field), and, from
/// [pricing], where its price comes from.
List<LineFact> orderEditorLineFacts(BuildContext context, OrderEditorForm form, LinePricing? pricing, StandaloneLineForm line) {
  final l10n = context.l10n;
  final key = 'order-line-${form.doc.lines.indexOf(line)}';
  return [
    if (form.origins[line.lineId] case final origin?) orderLineOriginFact(l10n, origin, key: '$key-from-quote'),
    ...orderLineDateFacts(context, form.dates[line.lineId], keyPrefix: key, wanted: false),
    ...?pricing?.facts(l10n, line, key: '$key-price-source'),
  ];
}
