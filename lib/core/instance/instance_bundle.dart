// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

/// One migration file of the schema, in order.
typedef InstanceMigration = ({String name, String sql});

/// One edge function with its sources.
typedef InstanceFunction = ({
  String slug,
  bool verifyJwt,
  List<({String name, String content})> files,
});

/// Everything a new instance needs: the schema as its migrations in order
/// and the edge functions with their sources. Each build of the app makes it
/// from `supabase/` and puts it at [assetPath], where the repository keeps a
/// small fixed file (packages/deskilo_asset_gzip).
class InstanceBundle {
  const InstanceBundle({required this.schema, required this.functions});

  final List<InstanceMigration> schema;
  final List<InstanceFunction> functions;

  /// The last migration's number — what an instance built from this
  /// bundle is at.
  String get schemaVersion =>
      schema.isEmpty ? '' : schema.last.name.split('_').first;

  static const assetPath = 'assets/instance/bundle.json';
}

/// The bundle this app carries is no bundle, or belongs to another version of
/// the app. A server set up or checked with it would not fit this app, so
/// neither happens; the words for the person are `instanceBundleUnusable`.
class InstanceBundleUnusable implements Exception {
  const InstanceBundleUnusable(this.detail);

  /// What was found instead, for the trace.
  final String detail;

  @override
  String toString() => 'InstanceBundleUnusable: $detail';
}

/// Reads a bundle from its JSON. Anything else, the small file the repository
/// keeps at [InstanceBundle.assetPath] included, is an
/// [InstanceBundleUnusable].
InstanceBundle parseInstanceBundle(String json) {
  final decoded = jsonDecode(json);
  if (decoded is! Map || decoded['schema'] is! List || decoded['functions'] is! List) {
    throw const InstanceBundleUnusable('the file holds no schema and no functions');
  }
  return InstanceBundle(
    schema: [
      for (final m in decoded['schema'] as List)
        (name: (m as Map)['name'] as String, sql: m['sql'] as String),
    ],
    functions: [
      for (final f in decoded['functions'] as List)
        (
          slug: (f as Map)['slug'] as String,
          verifyJwt: f['verifyJwt'] as bool? ?? true,
          files: [
            for (final file in f['files'] as List)
              (
                name: (file as Map)['name'] as String,
                content: file['content'] as String,
              ),
          ],
        ),
    ],
  );
}
