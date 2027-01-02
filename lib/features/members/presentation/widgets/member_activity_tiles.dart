// SPDX-License-Identifier: AGPL-3.0-or-later
// #2494 — the money, booking, customer and billing rows and the quick actions
// of the member profile. Split out of member_page (was a part file).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../money/presentation/widgets/member_billing_tiles.dart';
import '../../../money/presentation/widgets/negotiation_card.dart';
import '../../../workspace/domain/booking_policies.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/member_actions.dart';
import '../../../workspace/domain/overage_policy.dart';
import '../../../workspace/domain/site.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/member_admin_actions.dart';
import '../../../workspace/presentation/member_customer_capacity.dart';
import '../../../workspace/presentation/member_einvoice_address_tile.dart';
import '../../../workspace/presentation/member_vat_treatment.dart';
import '../../../workspace/providers/workspace_providers.dart';
import 'member_admin_tiles.dart';
import 'member_page_context.dart';

/// What the member has left and has shown: carnets, allowance, tax papers.
List<Widget> _memberMoneyTiles(
  Member m,
  Set<WorkspaceFeature> f,
  Set<WorkspacePermission> p, {
  required bool own,
}) => [
  // carnets, VIES, certificates
  // #3863 — a carnet is spent by place bookings, so only with the places.
  if (f.contains(WorkspaceFeature.placeBooking) &&
      f.contains(WorkspaceFeature.carnets) &&
      !m.isKiosk)
    MemberCarnetTile(
      memberId: m.id,
      canSell: p.contains(WorkspacePermission.issueInvoices),
    ), // #1279
  // #4843 -- the month's allowance left, the booking sheet's figure
  // (a member's statement: for who reads the finances, as the server's member_statement asks)
  if (f.contains(WorkspaceFeature.placeBooking) &&
      !m.isKiosk &&
      (p.contains(WorkspacePermission.viewFinances) || p.contains(WorkspacePermission.issueInvoices)))
    MemberAllowanceTile(memberId: m.id),
  // #4718 -- what the member holds of the business's catalogue: theirs to read, and for who reads the finances or manages
  // the services, as the server's use_catalogue_balance_v1 asks
  if (f.contains(WorkspaceFeature.useCatalogue) &&
      !m.isKiosk &&
      (own || p.contains(WorkspacePermission.viewFinances) || p.contains(WorkspacePermission.manageServices)))
    HeldUsesTile(workspaceId: m.workspaceId, memberId: m.id),
  if (f.contains(WorkspaceFeature.viesVerification) &&
      !m.isKiosk &&
      p.contains(WorkspacePermission.issueInvoices))
    ViesCheckTile(workspaceId: m.workspaceId, memberId: m.id), // #2354
  if (f.contains(WorkspaceFeature.salesTax) &&
      !m.isKiosk &&
      p.contains(WorkspacePermission.manageBilling))
    MemberTaxCertificatesTile(
      workspaceId: m.workspaceId,
      memberId: m.id,
      canManage: true,
    ), // #2362
];

/// The button of [action] under [key] among the quick actions; none where the page does not offer it.
List<Widget> _quickAction(MemberPageContext c, MemberAction action, {required Key key}) => [
  if (c.look(action) case final look?)
    FilledButton.tonalIcon(key: key, icon: Icon(look.icon), label: Text(look.label), onPressed: look.run),
];

/// What the viewer may do at once: write, call, record a service, send the agreement.
List<Widget> memberQuickActions(MemberPageContext c) => <Widget>[
  ..._quickAction(c, MemberAction.message, key: const ValueKey('member-page-action-message')),
  if (c.onWhatsapp != null)
    FilledButton.tonalIcon(
      key: const ValueKey('member-page-action-wa'),
      icon: const Icon(Icons.chat_outlined),
      label: Text(c.l10n.directoryWhatsapp),
      onPressed: c.onWhatsapp,
    ),
  if (c.email.isNotEmpty && !c.isSelf)
    FilledButton.tonalIcon(
      key: const ValueKey('member-page-action-email'),
      icon: const Icon(Icons.mail_outline),
      label: Text(c.l10n.memberPageEmailAction),
      onPressed: () => c.launch(Uri(scheme: 'mailto', path: c.email)),
    ),
  ..._quickAction(c, MemberAction.service, key: const ValueKey('member-page-action-service')),
  ..._quickAction(c, MemberAction.agreement, key: const ValueKey('member-page-action-agreement')),
];

/// How much the member may reserve, with who they are as a customer between the limits and the whole level.
List<Widget> memberBookingTiles(MemberPageContext c) {
  final member = c.member;
  final l10n = c.l10n;
  return <Widget>[
    ...memberActionRow(
      c,
      MemberAction.reservationLimit,
      tileKey: const ValueKey('member-page-reservation-limit'),
      subtitle: member.maxActiveReservations == null
          ? l10n.memberReservationLimitNone
          : '${member.maxActiveReservations}',
    ),
    ...memberActionRow(
      c,
      MemberAction.simultaneousLimit,
      tileKey: const ValueKey('member-page-simultaneous'),
      subtitle: member.maxSimultaneousReservations == null
          ? l10n.memberPageWorkspaceDefaultValue(BookingPolicies.allowanceFor(null, c.policies))
          : '${member.maxSimultaneousReservations}',
    ),
    // the customer rows stand in this group for whoever sets the allowances
    if (c.facts.setsAllowances) ..._memberCustomerTiles(c),
    if (c.look(MemberAction.levelPermission) case final look?)
      SwitchListTile(
        key: const ValueKey('member-page-level'),
        secondary: Icon(look.icon),
        title: Text(l10n.memberPageLevelTitle),
        subtitle: Text(look.label),
        value: member.canReserveLevel,
        onChanged: (_) => look.run(),
      ),
  ];
}

/// Who the member is as a customer: VAT treatment, business or consumer,
/// e-invoice address and the site their documents carry.
List<Widget> _memberCustomerTiles(MemberPageContext c) {
  final invoicer = c.facts.may(WorkspacePermission.issueInvoices) &&
      c.facts.on(WorkspaceFeature.invoicing);
  return <Widget>[
    // #985 — who this member is for VAT.
    if (c.canAdmin && c.facts.on(WorkspaceFeature.vatCounterparty))
      MemberManageTile(
        tileKey: const ValueKey('member-page-vat-treatment'),
        icon: Icons.account_balance_outlined,
        title: c.l10n.memberVatTreatmentLabel,
        subtitle: vatTreatmentName(
          c.l10n,
          VatTreatment.fromWire(c.member.vatTreatment),
        ),
        onTap: () => pickMemberVatTreatment(c.context, c.ref, c.member),
      ),
    // #1916 — whether this customer acts as a business or a consumer.
    if (invoicer)
      MemberManageTile(
        tileKey: const ValueKey('member-page-customer-capacity'),
        icon: Icons.storefront_outlined,
        title: c.l10n.customerCapacityLabel,
        subtitle: customerCapacityName(c.l10n, c.member.customerCapacity),
        onTap: () => pickMemberCustomerCapacity(c.context, c.ref, c.member),
      ),
    // #2358 — where this customer receives e-invoices.
    if (invoicer)
      MemberEInvoiceAddressTile(member: c.member),
    // #945 — the site whose address this member's documents carry.
    if (c.canAdmin && c.facts.on(WorkspaceFeature.multiSite))
      MemberManageTile(
        tileKey: const ValueKey('member-page-home-site'),
        icon: Icons.location_city_outlined,
        title: c.l10n.memberHomeSiteLabel,
        subtitle:
            (c.ref.watch(sitesProvider).value ?? const <Site>[])
                .where(
                  (s) => c.member.homeSiteId == null
                      ? s.isDefault
                      : s.id == c.member.homeSiteId,
                )
                .map((s) => s.name)
                .firstOrNull ??
            (c.l10n.memberHomeSiteDefault),
        onTap: () => pickMemberHomeSite(c.context, c.ref, c.member),
      ),
  ];
}

/// What the member has, pays and agreed on.
List<Widget> memberBillingTiles(MemberPageContext c) {
  final member = c.member;
  final l10n = c.l10n;
  return <Widget>[
    ..._memberMoneyTiles(member, c.facts.features, c.facts.rights, own: c.isSelf),
    ...memberActionRow(
      c,
      MemberAction.subscription,
      tileKey: const ValueKey('member-page-subscription'),
      subtitle: subscriptionText(l10n, appFormatOf(c.context), member.subscriptionPct),
    ),
    ...memberActionRow(
      c,
      MemberAction.overage,
      tileKey: const ValueKey('member-page-overage'),
      subtitle: switch (member.overagePolicy) {
        OveragePolicy.blocked => l10n.overagePolicyBlocked,
        OveragePolicy.payg => l10n.overagePolicyPayg,
        OveragePolicy.package => l10n.overagePolicyPackage,
      },
    ),
    if (c.offers(MemberAction.negotiation))
      MemberNegotiationTile(memberId: member.id, memberName: c.name, isOwner: c.isOwner),
  ];
}
