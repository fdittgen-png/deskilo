// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bar of the page that writes a new invoice.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../invoicing/invoicing_customer_actions.dart' show invoicesPath;

/// The title, and the way out: back to the invoices, the draft left behind.
AppBar standaloneInvoiceBar(BuildContext context) => AppBar(
  title: PageTitle(context.l10n.invoiceCreate),
  actions: [
    HelpDot(
      context.l10n.standaloneInvoiceMore,
      anchor: MoneyHelpAnchor.moneyStandaloneInvoice,
    ),
  ],
  leading: CloseButton(
    key: const ValueKey('standalone-close'),
    onPressed: () => context.go(invoicesPath),
  ),
);
