// SPDX-License-Identifier: AGPL-3.0-or-later
//
// For whom a WhatsApp group is, in words.
import 'package:flutter/widgets.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/whatsapp_group.dart';
import '../../providers/whatsapp_group_providers.dart';

/// Asks for the choices of [workspaceId] in the language of the page.
WhatsappChoicesOf whatsappChoicesOf(BuildContext context, String workspaceId) =>
    (workspaceId: workspaceId, language: Localizations.localeOf(context).languageCode);

/// What a kind of audience is called where it is chosen.
String whatsappKindWord(AppLocalizations l10n, WhatsappAudienceKind kind) => switch (kind) {
  WhatsappAudienceKind.everybody => l10n.whatsappForEverybody,
  WhatsappAudienceKind.roles => l10n.whatsappForRoles,
  WhatsappAudienceKind.activity => l10n.whatsappForActivity,
  WhatsappAudienceKind.classOf => l10n.whatsappForClass,
  WhatsappAudienceKind.course => l10n.whatsappForCourse,
  WhatsappAudienceKind.site => l10n.whatsappForSite,
  WhatsappAudienceKind.unknown => l10n.whatsappForUnknown,
};

/// The roles every business has, with what they are called.
List<WhatsappAudienceChoice> whatsappBaseRoles(AppLocalizations l10n) => [
  (id: 'owner', name: l10n.memberRoleOwner),
  (id: 'co_owner', name: l10n.memberCoOwnerChip),
  (id: 'admin', name: l10n.memberRoleAdmin),
  (id: 'member', name: l10n.whatsappRoleMember),
];

/// [audience] in one line, with the names [choices] knows. While they are being read the kind stands alone; something that is not
/// among them is said to be gone.
String whatsappAudienceLine(AppLocalizations l10n, WhatsappAudience audience, WhatsappAudienceChoices? choices) {
  final kind = whatsappKindWord(l10n, audience.kind);
  final roles = [...whatsappBaseRoles(l10n), ...?choices?[WhatsappAudienceKind.roles]];
  String? named(List<WhatsappAudienceChoice> among, String? id) => among.where((choice) => choice.id == id).firstOrNull?.name;
  return switch (audience.kind) {
    WhatsappAudienceKind.everybody || WhatsappAudienceKind.unknown => kind,
    WhatsappAudienceKind.roles => [for (final role in audience.roles) ?named(roles, role) ?? (choices == null ? null : l10n.whatsappForGone)].join(', '),
    _ when choices == null => kind,
    _ => l10n.labelWithValue(kind, named(choices[audience.kind] ?? const [], audience.id) ?? l10n.whatsappForGone),
  };
}
