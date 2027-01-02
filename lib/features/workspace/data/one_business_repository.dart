// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/workspace.dart';
import 'supabase_workspace_repository.dart';

/// The business of a visit, and no other: the made-up person may be in more of them, and the line above the page names this one.
/// From one to the next the visitor goes by that line.
class OneBusinessRepository extends SupabaseWorkspaceRepository {
  OneBusinessRepository(super._client, this._id);

  final String _id;

  @override
  Future<List<Workspace>> fetchMyWorkspaces() async => [
    for (final business in await super.fetchMyWorkspaces())
      if (business.id == _id) business,
  ];

  @override
  Future<String?> fetchDefaultWorkspaceId() async => _id;
}
