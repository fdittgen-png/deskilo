// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The text of an invitation, in the language of whoever reads it.
import '../../../../core/backend/backend_settings.dart';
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

/// Builds the invitation text for [languageCode] (0049): the workspace's
/// custom template when set — its {tag}s filled — otherwise the localized
/// built-in message explaining download → account → join.
///
/// [monospaceCode] wraps the code in WhatsApp's ```…``` monospace markers
/// (#318) so it renders as a visually distinct code; [InviteUriCodec.
/// extractCode] strips them back out when the whole message is pasted into
/// the join field. The caller has waited for the words of [languageCode].
String buildInvitationMessage({
  required Workspace workspace,
  required String code,
  required InviteRole role,
  required String languageCode,
  String firstName = '',
  String lastName = '',
  String phone = '',
  bool monospaceCode = false,
  BackendEndpoint? target,
}) {
  // #1652 — with [target], the link names the server it was issued on.
  final link = InviteUriCodec.encode(code: code, role: role, target: target);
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
    return l10n.invitationDefaultTemplate(
      firstName.isEmpty ? '' : ' $firstName',
      workspace.name,
      shownCode,
      StoreLinks.downloadLine,
      link,
    );
  }
  return fillInvitationTemplate(template, {
    'firstName': firstName,
    'lastName': lastName,
    'phone': phone,
    'workspaceName': workspace.name,
    'workspaceId': shownCode,
    'inviteLink': link,
    'downloadUrl': StoreLinks.downloadLine,
    'role': role == InviteRole.admin
        ? (l10n.inviteRoleAdmin)
        : (l10n.inviteRoleMember),
  });
}
