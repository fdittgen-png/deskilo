// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From a purchase or a booking that waits for its payment to the invoice that pays it.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/asked_invoice_provider.dart';
import '../providers/finance_business_key_provider.dart';
import 'my_finances_route.dart';

/// Takes the person to their finances of the business [workspaceId] and, when [invoiceId] is known, opens that invoice
/// there with its ways to pay. The invoice was made a moment ago: asking for it also makes My finances read again.
///
/// [atHome] says that the page stands outside the business and read it on the person's home server.
void payInMyFinances(
  ProviderContainer container,
  GoRouter? router, {
  required String workspaceId,
  String? invoiceId,
  bool atHome = false,
}) {
  if (router == null) return;
  if (invoiceId != null) {
    container.read(askedInvoiceProvider.notifier).ask((workspaceId: workspaceId, invoiceId: invoiceId));
  }
  final key = container.read(financeBusinessKeyProvider((workspaceId: workspaceId, atHome: atHome)));
  unawaited(router.push(myFinancesRoute(workspaceId: key)));
}
