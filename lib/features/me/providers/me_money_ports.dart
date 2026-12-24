// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Me asks of the money feature about one business: the invoices still open there, and giving back an access to
// invoices. Me states the two questions; the app, which knows both features, answers them (lib/app/me_money_wiring.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How many invoices I still owe or read as open at the business with this id.
typedef OpenInvoicesAt = Future<int> Function(String workspaceId);

/// Gives back my access with this grant id; whether the server ended it.
typedef EndBillingAccess = Future<bool> Function(String grantId);

/// The open invoices of a business. Unwired it fails, and a question says that they are not known.
final openInvoicesAtProvider = Provider<OpenInvoicesAt>(
  (ref) => (_) async => throw StateError('the open invoices are not wired'),
);

/// The act that ends one of my accesses to invoices. Unwired nothing ends, and the act says that it failed.
final endBillingAccessProvider = Provider<EndBillingAccess>((ref) => (_) async => false);
