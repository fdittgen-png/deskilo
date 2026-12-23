// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person is told once an order is sent and an agreed price could not be written to the supplier's articles.
import 'package:flutter/widgets.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';

/// Tells the person which items of a sent order could not be remembered for its supplier; says nothing when all were.
void tellNotRemembered(BuildContext context, List<String> failed) {
  if (failed.isEmpty || !context.mounted) return;
  AppSnack.error(context, context.l10n.purchaseOrderRememberFailed(failed.join(', ')));
}
