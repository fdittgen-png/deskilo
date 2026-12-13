// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

// #2386, #4408 — the feature registry in display order: the end of the mid part, the records an accountant's work keeps
// per business (the export numbers, who files the VAT, the credit notes). The mid part spreads it where it stood.
const Map<WorkspaceFeature, FeatureManifestEntry> accountingFeatureManifest = {
  // #4532 — the settings an accountant's file needs (DATEV's consultant and client numbers, account length, debtor and creditor bases) kept per
  // issuer instead of typed on every export. Off until an owner asks for it; the export asks for the numbers as before.
  WorkspaceFeature.accountingExportProfiles: FeatureManifestEntry(
    feature: WorkspaceFeature.accountingExportProfiles,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.accountingConnectors,
    defaultOn: false,
  ),
  // #4533 — who files a VAT return, kept per business and country with the date each fact applies from (tax office, tax number, period,
  // the Italian declarant, the Spanish flags), and frozen on each return. Off: the file is built from the business as it stands now and the
  // country's facts are asked each time, as before.
  WorkspaceFeature.vatFilingProfiles: FeatureManifestEntry(
    feature: WorkspaceFeature.vatFilingProfiles,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.vatDeclarations,
    defaultOn: false,
  ),
  // #4558 — an issued invoice without a month is corrected by a credit note that cites it and the lines it credits, and
  // brings the credited goods back to stock. Off until an owner asks for it; the invoice can be marked erroneous as before.
  WorkspaceFeature.invoiceCreditNotes: FeatureManifestEntry(
    feature: WorkspaceFeature.invoiceCreditNotes,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.standaloneInvoicing,
    defaultOn: false,
  ),
};
