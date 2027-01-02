// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The text of an invitation, in the language of whoever reads it.
import '../../../../core/l10n/language_words.dart';
import '../../domain/invitation_message.dart';
import '../../domain/invite_uri.dart';
import '../../domain/workspace.dart';

/// The five help/app languages, by endonym — the invitee reads the
/// message, so the sender picks THEIR language, defaulting to the app's.
const inviteLanguages = <String, String>{
  'en': 'English',
  'fr': 'Français',
  'de': 'Deutsch',
  'es': 'Español',
  'it': 'Italiano',
};

/// Who is invited, as far as the sender wrote it down.
class Invitee {
  const Invitee({this.role = InviteRole.user, this.firstName = '', this.lastName = '', this.phone = ''});

  /// What the code lets this person join as.
  final InviteRole role;
  final String firstName;
  final String lastName;
  final String phone;
}

/// Builds the invitation text for [languageCode] (0049): the workspace's
/// custom template when set — its {tag}s filled — otherwise the localized
/// built-in message explaining download → account → join.
///
/// [monospaceCode] wraps the code in WhatsApp's ```…``` monospace markers
/// (#318) so it renders as a visually distinct code; [InviteUriCodec.
/// extractCode] strips them back out when the whole message is pasted into
/// the join field. The caller has waited for the words of [languageCode].
///
/// With [link] (InviteUriCodec.webLink) the message holds an address any
/// browser opens. Without one it says how to type the code, and holds none.
String buildInvitationMessage({
  required Workspace workspace,
  required String code,
  required String languageCode,
  Invitee invitee = const Invitee(),
  bool monospaceCode = false,
  String? link,
}) {
  final shownCode = monospaceCode ? '```$code```' : code;
  final l10n = wordsInMemory(languageCode);
  // #486 — the chosen language's own template wins; the legacy single
  // template is the fallback for every language; else the built-in.
  final perLocale =
      ((workspace.invitationTemplates[languageCode] as String?) ?? '')
          .trim();
  final template = perLocale.isNotEmpty
      ? perLocale
      : workspace.invitationTemplate.trim();
  if (template.isEmpty) {
    final to = invitee.firstName.isEmpty ? '' : ' ${invitee.firstName}';
    return link == null
        ? l10n.invitationCodeTemplate(to, workspace.name, shownCode, StoreLinks.downloadLine)
        : l10n.invitationDefaultTemplate(to, workspace.name, shownCode, StoreLinks.downloadLine, link);
  }
  return fillInvitationTemplate(template, {
    'firstName': invitee.firstName,
    'lastName': invitee.lastName,
    'phone': invitee.phone,
    'workspaceName': workspace.name,
    'workspaceId': shownCode,
    'inviteLink': link ?? l10n.invitationTypeCode(code),
    'downloadUrl': StoreLinks.downloadLine,
    'role': invitee.role == InviteRole.admin
        ? (l10n.inviteRoleAdmin)
        : (l10n.inviteRoleMember),
  });
}
