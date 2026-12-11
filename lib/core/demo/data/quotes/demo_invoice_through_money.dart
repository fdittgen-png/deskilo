// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 / #4880 -- an accepted quote or a confirmed order becomes its invoice through the space's own money, as the
// server issues it: the draft of what was accepted saved and previewed against it, then issued from the space's one
// invoice series (demoDrawNumber), so the invoice is in the register, in the receivables and opens.
import 'demo_quotes_domain.dart';

/// What a quote or an order accepted: its total, its currency and the key its review digest is named by.
typedef DemoAccepted = ({int totalCents, String currency, String digestKey});

/// The prepared conversion: what the review reads, the draft that is issued and the digest a changed total must be
/// reviewed against (empty: nothing changed).
typedef DemoPrepared = ({QuoteConversionPrep prep, String draftId, String digest});

/// Saves [draft] in [commands]' money and previews it against [accepted].
Future<DemoPrepared> demoPrepareInvoice(
  StandaloneInvoiceCommands commands,
  String workspaceId,
  StandaloneDraft draft,
  DemoAccepted accepted,
) async {
  final saved = await commands.saveDraft(workspaceId: workspaceId, draft: draft);
  final preview = await commands.preview(
    workspaceId: workspaceId,
    draftId: saved.draftId,
    revision: saved.revision,
  );
  final changed =
      preview.missing.isEmpty && preview.totalCents != accepted.totalCents;
  final digest = changed ? 'demo-${accepted.digestKey}-${preview.totalCents}' : '';
  return (
    prep: QuoteConversionPrep(
      draftRevision: saved.revision,
      missing: preview.missing,
      acceptedTotalCents: accepted.totalCents,
      wouldBeTotalCents: preview.totalCents,
      currency: preview.currency.isEmpty ? accepted.currency : preview.currency,
      contextChanged: changed,
      reviewDigest: digest,
    ),
    draftId: saved.draftId,
    digest: digest,
  );
}
