// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words and the page of each connection a moved business makes again.
import '../../../../core/navigation/routes.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/business_connections.dart';

/// The heading of [group].
String connectionGroupName(AppLocalizations l10n, ConnectionGroup group) => switch (group) {
  ConnectionGroup.payments => l10n.invoicePdfPayments,
  ConnectionGroup.einvoices => l10n.moveConnGroupEinvoices,
  ConnectionGroup.tills => l10n.moveConnGroupTills,
  ConnectionGroup.badges => l10n.memberBadgesTooltip,
  ConnectionGroup.publicPage => l10n.setupStepTitlePublicPage,
  ConnectionGroup.accounting => l10n.setupStepTitleAccounting,
  ConnectionGroup.assistants => l10n.moveConnGroupAssistants,
  ConnectionGroup.others => l10n.moveConnGroupOthers,
};

/// What [kind] is called.
String connectionKindName(AppLocalizations l10n, ConnectionKind kind) => switch (kind) {
  ConnectionKind.payments => l10n.moveConnPayments,
  ConnectionKind.einvoices => l10n.moveConnEinvoices,
  ConnectionKind.tse => l10n.moveConnTse,
  ConnectionKind.terminals => l10n.moveConnTerminals,
  ConnectionKind.boards => l10n.moveConnBoards,
  ConnectionKind.badges => l10n.moveConnBadges,
  ConnectionKind.publicPage => l10n.setupStepTitlePublicPage,
  ConnectionKind.accounting => l10n.moveConnAccounting,
  ConnectionKind.assistants => l10n.mcpAssistantsTitle,
  ConnectionKind.calendars => l10n.moveConnCalendars,
  ConnectionKind.partners => l10n.moveConnPartners,
  ConnectionKind.invitations => l10n.moveConnInvitations,
};

/// What comes along by itself with [kind], and what somebody has to do.
String connectionKindDo(AppLocalizations l10n, ConnectionKind kind) => switch (kind) {
  ConnectionKind.payments => l10n.moveConnPaymentsDo,
  ConnectionKind.einvoices => l10n.moveConnEinvoicesDo,
  ConnectionKind.tse => l10n.moveConnTseDo,
  ConnectionKind.terminals => l10n.moveConnTerminalsDo,
  ConnectionKind.boards => l10n.moveConnBoardsDo,
  ConnectionKind.badges => l10n.moveConnBadgesDo,
  ConnectionKind.publicPage => l10n.moveConnPublicPageDo,
  ConnectionKind.accounting => l10n.moveConnAccountingDo,
  ConnectionKind.assistants => l10n.moveConnAssistantsDo,
  ConnectionKind.calendars => l10n.moveConnCalendarsDo,
  ConnectionKind.partners => l10n.moveConnPartnersDo,
  ConnectionKind.invitations => l10n.moveConnInvitationsDo,
};

/// The page where [kind] is connected.
String connectionPage(ConnectionKind kind) => switch (kind) {
  ConnectionKind.payments => Routes.paymentConfig,
  ConnectionKind.einvoices => Routes.einvoiceConfig,
  ConnectionKind.tse => '/till',
  ConnectionKind.terminals => Routes.settingsDevices,
  ConnectionKind.boards => Routes.badgeKiosks,
  ConnectionKind.badges || ConnectionKind.invitations => Routes.members,
  ConnectionKind.publicPage => Routes.settingsPublicPage,
  ConnectionKind.accounting => Routes.moneyAccounting,
  ConnectionKind.assistants => Routes.settingsAssistants,
  ConnectionKind.calendars => Routes.calendar,
  ConnectionKind.partners => Routes.settingsCustomerLinks,
};
