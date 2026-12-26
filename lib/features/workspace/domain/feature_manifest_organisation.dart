// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

export 'feature_manifest_shell.dart';

/// #4004 — the organisation of a customer's businesses (decision 0052), and
/// (#4164) the billing customers, after the registry's parts and the stock
/// flags, in display order.
const Map<WorkspaceFeature, FeatureManifestEntry> organisationFeatureManifest =
    {
      // #4004 — the head business makes an organisation of a customer's
      // businesses, one house per country or currency (decision 0052). On by
      // default, in the core tier, so a new business has it: an owner who never
      // makes one sees nothing of it. Leaving an organisation and reading it
      // never depend on it.
      WorkspaceFeature.organisation: FeatureManifestEntry(
        feature: WorkspaceFeature.organisation,
        surface: FeatureSurface.settings,
        tier: FeatureTier.core,
      ),
      // #4164 — the billing customers (people and businesses invoiced with or
      // without an account) and the editor of their billing identity. Asked
      // for, under invoicing: a business that never invoices a customer
      // outside its members never sees it.
      WorkspaceFeature.billingCustomers: FeatureManifestEntry(
        feature: WorkspaceFeature.billingCustomers,
        surface: FeatureSurface.money,
        tier: FeatureTier.platform,
        requires: WorkspaceFeature.invoicing,
        defaultOn: false,
      ),
      // #4166 — the quotes a business makes to its billing customers, and
      // the one conversion of an accepted quote into an invoice. Asked for,
      // under the invoices without a member-month, which an accepted quote becomes.
      WorkspaceFeature.customerQuotes: FeatureManifestEntry(
        feature: WorkspaceFeature.customerQuotes,
        surface: FeatureSurface.money,
        tier: FeatureTier.platform,
        requires: WorkspaceFeature.standaloneInvoicing,
        // a quote goes to a customer on file
        alsoNeeds: {WorkspaceFeature.billingCustomers},
        defaultOn: false,
      ),
      // #4178 — the engagement a service becomes once it is ordered: its
      // state and history, beside the quote and the invoice. Asked for, under
      // the billing customers it is owed to.
      WorkspaceFeature.serviceFulfilment: FeatureManifestEntry(
        feature: WorkspaceFeature.serviceFulfilment,
        surface: FeatureSurface.money,
        tier: FeatureTier.platform,
        requires: WorkspaceFeature.billingCustomers,
        // what is done is invoiced
        alsoNeeds: {WorkspaceFeature.standaloneInvoicing},
        defaultOn: false,
      ),
      // #4621 — a person who runs two or more businesses opens on a summary of them all: today, what needs them, the
      // figures. On by default, in the core tier: a person with one business never sees it, and switching it off
      // keeps the landing in the last business.
      WorkspaceFeature.businessesSummary: FeatureManifestEntry(
        feature: WorkspaceFeature.businessesSummary,
        surface: FeatureSurface.everywhere,
        tier: FeatureTier.core,
      ),
      // #4690 — a place of the business rented out to a member or a billing customer, as a booking priced by the
      // place's rental fees. Under the places; the rental also needs the pages of money, and a billing customer the
      // customers for invoices, which the command and the app check themselves (one parent per flag). Asked for.
      WorkspaceFeature.spaceRental: FeatureManifestEntry(
        feature: WorkspaceFeature.spaceRental,
        surface: FeatureSurface.reserve,
        tier: FeatureTier.platform,
        requires: WorkspaceFeature.placeBooking,
        // the rent is seen and invoiced on the pages of money
        alsoNeeds: {WorkspaceFeature.moneyTab},
        defaultOn: false,
        since: 1110,
      ),
      // #4623 — what a billing customer ordered, between the quote and the invoice: confirmed, delivered and invoiced
      // from it. Under the billing customers (who are invoiced); the quotes are optional. Asked for.
      WorkspaceFeature.salesOrders: FeatureManifestEntry(
        feature: WorkspaceFeature.salesOrders,
        surface: FeatureSurface.money,
        tier: FeatureTier.platform,
        requires: WorkspaceFeature.billingCustomers,
        // an order ends in an invoice
        alsoNeeds: {WorkspaceFeature.standaloneInvoicing},
        defaultOn: false,
        since: 1115,
      ),
      // #4718 — one catalogue of what a customer buys to use the business: the memberships, passes and single uses of
      // the coworking and the studio on one Master data page. Under the money tab. Asked for.
      WorkspaceFeature.useCatalogue: FeatureManifestEntry(
        feature: WorkspaceFeature.useCatalogue,
        surface: FeatureSurface.money,
        tier: FeatureTier.platform,
        requires: WorkspaceFeature.moneyTab,
        defaultOn: false,
        since: 1119,
      ),
      // #4731 — how long each form takes to show and what it waits for, sent to the installation's operator (beside the
      // error reports, under the person's Privacy switch too). Platform administration; asked for.
      WorkspaceFeature.performanceTraces: FeatureManifestEntry(
        feature: WorkspaceFeature.performanceTraces,
        surface: FeatureSurface.settings,
        tier: FeatureTier.platform,
        defaultOn: false,
        since: 1127,
      ),
      // #2833 (ADR 0055, decision 7) — the person's search of the published businesses' own availability, compared
      // under one key: the installation decides it, as the personal shell; a business only what it publishes.
      WorkspaceFeature.availabilitySearch: FeatureManifestEntry(
        feature: WorkspaceFeature.availabilitySearch,
        surface: FeatureSurface.everywhere,
        tier: FeatureTier.platform,
        defaultOn: false,
        since: 1145,
      ),
};
