// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invitation of a WhatsApp group looks like: the settings check it before the server does.

/// What a link into a WhatsApp group looks like. The server judges by the same
/// rule (whatsapp_link_ok); one table of examples is read by the tests of both.
abstract final class WhatsappGroupRules {
  /// Every WhatsApp group invite link starts with this — anything else
  /// is not a group invite and is rejected client- AND server-side.
  static const String linkPrefix = 'https://chat.whatsapp.com/';

  /// Whether [link] is an invitation into a WhatsApp group.
  ///
  /// The address, a code, and after it at most a query of plain name=value
  /// pairs: which names WhatsApp appends is its own choice.
  static bool isInvitation(String link) =>
      _invitation.hasMatch(link) && link.split('?').skip(1).join('?').length <= 200;

  static final _invitation = RegExp(
    '^${RegExp.escape(linkPrefix)}(invite/)?[A-Za-z0-9_-]{4,64}/?'
    r'(\?[A-Za-z0-9._%-]+=[A-Za-z0-9._%-]*(&[A-Za-z0-9._%-]+=[A-Za-z0-9._%-]*)*)?$',
  );

  /// '' (no group) or a real chat.whatsapp.com invite link.
  static bool isValid(String link) => link.isEmpty || isInvitation(link);
}
