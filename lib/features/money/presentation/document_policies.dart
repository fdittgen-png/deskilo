// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/policy_read.dart';
import '../../../core/trace/trace_logger.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart';
import '../providers/payment_term_profile_providers.dart';

/// #3742 — the policies a document is drawn from (the owner's template and
/// reminder rules), read before it is: a failure is asked again, a read
/// still running is awaited; #4522 -- with them, the payment-term profiles a document not yet issued prints under. Every action that prints, shares, previews or
/// sends calls this first, under its print guard.
Future<void> readDocumentPolicies(WidgetRef ref) async {
  await readPolicy(ref, invoicePdfTemplateProvider, invoicePdfTemplateProvider.future);
  await readPolicy(ref, dunningRulesProvider, dunningRulesProvider.future);
  await readPolicy(ref, documentPaymentTermProfilesProvider, documentPaymentTermProfilesProvider.future);
  // #4892 — and the archive and its matches a document's balance is read
  // from (`invoiceBalanceFor`): what was paid and credited is printed as read.
  await readPolicy(ref, invoicesProvider, invoicesProvider.future);
  await readPolicy(ref, invoiceMatchesProvider, invoiceMatchesProvider.future);
  // the people a document names: unread, it names nobody and prints all the same
  try {
    await ref.read(workspaceMembersProvider.future);
    await ref.read(memberProfilesAsSentProvider);
  } on Object catch (e, st) {
    // the next document asks for them again
    memberProfileReads.forEach(ref.invalidate);
    TraceLogger.instance.warn('money', 'the people of a document were not read', error: e, stackTrace: st);
  }
}
