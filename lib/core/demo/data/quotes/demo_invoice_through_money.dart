// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 / #4880 -- an accepted quote or a confirmed order becomes its invoice through the space's own money, as the
// server issues it: the draft of what was accepted saved and previewed against it, then issued from the space's one
// invoice series (demoDrawNumber), so the invoice is in the register, in the receivables and opens.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../money/demo_standalone_invoice_commands.dart';
import 'demo_quotes_domain.dart';

/// What a quote or an order accepted: its total, its currency and the key its review digest is named by.
typedef DemoAccepted = ({int totalCents, String currency, String digestKey});

/// The prepared conversion: what the review reads, the draft that is issued and the digest a changed total must be
/// reviewed against (empty: nothing changed).
typedef DemoPrepared = ({QuoteConversionPrep prep, String draftId, String digest});

/// Saves [draft] in [commands]' money and previews it against [accepted]. [finalOf] names the quote and the order whose
/// final invoice it is, so that their paid deposits are taken off; [deposit] says of which quote or order it asks a deposit,
/// and for what each line does.
Future<DemoPrepared> demoPrepareInvoice(
  StandaloneInvoiceCommands commands,
  String workspaceId,
  StandaloneDraft draft,
  DemoAccepted accepted, {
  ({String? quoteId, String? orderId})? finalOf,
  ({List<String> kinds, String? quoteId, String? orderId})? deposit,
}) async {
  final saved = await commands.saveDraft(workspaceId: workspaceId, draft: draft);
  final deposits = commands is DemoStandaloneInvoiceCommands ? commands.deposits : null;
  if (finalOf?.quoteId case final quoteId?) deposits?.finalOf[saved.draftId] = quoteId;
  if (finalOf?.orderId case final orderId?) deposits?.finalOfOrder[saved.draftId] = orderId;
  final origin = finalOf ?? (deposit == null ? null : (quoteId: deposit.quoteId, orderId: deposit.orderId));
  if (origin != null && commands is DemoStandaloneInvoiceCommands) {
    commands.abroad.origins[saved.draftId] = origin;
  }
  if (deposit != null) {
    deposits?.askedFor[saved.draftId] = deposit.kinds;
    if (commands is DemoStandaloneInvoiceCommands) commands.abroad.deposits.add(saved.draftId);
  }
  final preview = await commands.preview(
    workspaceId: workspaceId,
    draftId: saved.draftId,
    revision: saved.revision,
  );
  final deducted = [
    for (final l in preview.lines)
      if (l.deductsDeposit) l,
  ];
  // the deposit taken off is no change: the rest is compared with what was accepted less it
  final expected = deducted.fold(accepted.totalCents, (sum, l) => sum + l.amountCents);
  final changed = preview.missing.isEmpty && preview.totalCents != expected;
  final digest = changed ? 'demo-${accepted.digestKey}-${preview.totalCents}' : '';
  return (
    prep: QuoteConversionPrep(
      draftRevision: saved.revision,
      missing: preview.missing,
      acceptedTotalCents: accepted.totalCents,
      wouldBeTotalCents: preview.totalCents,
      currency: preview.currency.isEmpty ? accepted.currency : preview.currency,
      contextChanged: changed,
      depositRateChanged: deposits?.rateEdited.contains(saved.draftId) ?? false,
      reviewDigest: digest,
      lines: preview.lines,
      vatTotals: preview.vatTotals,
      deducted: deducted,
      deposit: QuoteDeposit.maybeFromJson(switch (deposits?.say(finalOf?.quoteId)) {
        final said? => JsonReader.of(said, context: 'the deposit of a Demo quote'),
        null => null,
      }),
    ),
    draftId: saved.draftId,
    digest: digest,
  );
}
