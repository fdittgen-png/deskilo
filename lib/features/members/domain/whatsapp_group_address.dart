// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address a printed QR code of a WhatsApp group holds: a page of DesKilo, never the invitation. So a replaced link needs no new print.

/// Names a WhatsApp group of a business without its link.
class WhatsappGroupAddress {
  const WhatsappGroupAddress({required this.workspaceId, required this.groupId});

  /// The group [uri] names, for an address that was scanned or opened; null for every other one.
  static WhatsappGroupAddress? of(Uri uri) {
    if (uri.scheme != _scheme || uri.host != _host) return null;
    final workspaceId = uri.queryParameters[_workspace] ?? '', groupId = uri.queryParameters[_group] ?? '';
    return workspaceId.isEmpty || groupId.isEmpty ? null : WhatsappGroupAddress(workspaceId: workspaceId, groupId: groupId);
  }

  static const _scheme = 'deskilo', _host = 'whatsapp-group', _workspace = 'ws', _group = 'group';

  final String workspaceId;
  final String groupId;

  /// What the QR code holds.
  String get qr => Uri(scheme: _scheme, host: _host, queryParameters: {_workspace: workspaceId, _group: groupId}).toString();
}
