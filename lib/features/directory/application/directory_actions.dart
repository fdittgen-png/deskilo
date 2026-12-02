// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/directory_location.dart';
import '../domain/public_workspace.dart';
import '../domain/publication_draft.dart';

/// #1847 — the owner's publication decisions (MANAGEMENT). Server
/// authorization remains authoritative for every operation.
class PublicationActions {
  const PublicationActions(this.repository);
  final PublicationRepository repository;
  /// #4409 — the owner's page, typed: the document's map stops here.
  Future<OwnPublicPage> ownPage(String workspace) async =>
      OwnPublicPage.fromAnswer(await repository.ownPage(workspace));

  /// Saves the typed edit. An inherited field in [following] is cleared,
  /// so it follows the workspace information; blank text remains an override.
  /// Answers the public projection of [workspace].
  Future<PublicWorkspace> savePage(
    String workspace,
    PublicationPatch document, {
    Set<String> following = const {},
    required bool published,
  }) {
    final normalized = <String, Object?>{
      for (final entry in document.fields.entries)
        entry.key: entry.value is String
            ? (entry.value as String).trim() : entry.value,
      for (final field in following.intersection(publicInheritedFields.toSet()))
        field: null,
    };
    final host = normalized['host_type'];
    if (host != null && !PublicHostType.accepts(host is String ? host : null)) {
      throw ArgumentError('invalid host type');
    }
    for (final key in ['website', 'image_url', 'plan_url']) {
      final value = normalized[key] ?? '';
      if (value is! String) throw ArgumentError('public link must be text');
      if (value.isEmpty) continue;
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw ArgumentError('public links require HTTPS');
      }
    }
    if (normalized.containsKey('latitude') || normalized.containsKey('longitude')) {
      final lat = normalized['latitude'], lon = normalized['longitude'];
      if ((lat == null) != (lon == null) ||
          (lat != null && (lat is! num || lon is! num ||
              DirectoryLocation.parse(lat, lon) == null))) {
        throw ArgumentError('invalid coordinates');
      }
    }
    final patch = document.mode == PublicationWriteMode.patch
        ? PublicationPatch.patch(normalized)
        : PublicationPatch.replace(normalized);
    return repository
        .savePage(workspace, patch, published: published)
        .then((preview) => PublicWorkspace(workspace, '', '', preview));
  }

  /// #2086 — back to the workspace information: [fields], or every
  /// inherited field when null.
  Future<OwnPublicPage> resetPage(
    String workspace, {
    Set<String>? fields,
  }) {
    if (fields != null &&
        (fields.isEmpty || !fields.every(publicInheritedFields.contains))) {
      throw ArgumentError('not an inherited public field');
    }
    return repository
        .resetPage(workspace, fields: fields)
        .then(OwnPublicPage.fromAnswer);
  }
}

/// #1847 — what a signed-in account does for itself from a public card
/// (PARTICIPANT): register an installation, ask to join.
class DirectoryActions {
  const DirectoryActions(this.repository);
  final DirectoryParticipantRepository repository;
  Future<void> register(String origin, String key) =>
      repository.register(origin.trim(), key.trim());

  /// #2343 — whether [origin] is linked to the global directory, or can be.
  Future<DirectoryLinkState> linkState(String origin, String key) =>
      repository.linkState(origin.trim(), key.trim());
  Future<void> apply(PublicWorkspace workspace) {
    if (workspace.id.isEmpty) throw ArgumentError('workspace required');
    return repository.apply(workspace);
  }
}

/// Account controls do not create, promote or reactivate workspace memberships.
class AccountContactActions {
  const AccountContactActions(this.repository);
  final AccountContactRepository repository;
  Future<void> setAvailability({required bool value}) => repository.setAvailability(value: value);
  Future<bool> adminVisibility(String workspace, {bool? visible}) =>
      repository.adminVisibility(workspace, visible: visible);
  Future<bool> employment(String member, {bool? employed}) =>
      repository.employment(member, employed: employed);
  Future<String?> conversationWith(String recipient) =>
      repository.conversationWith(recipient);
  Future<String> send(String recipient, String body) {
    final message = body.trim();
    if (recipient.isEmpty || message.isEmpty || message.length > 4000) {
      throw ArgumentError('invalid message');
    }
    return repository.send(recipient, message);
  }
}
