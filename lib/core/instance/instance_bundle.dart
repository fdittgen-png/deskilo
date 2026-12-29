// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import '../failure/app_failure.dart';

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
class InstanceBundleUnusable implements TypedRefusal {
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
  if (decoded case {'schema': final List<Object?> schema, 'functions': final List<Object?> functions}) {
    return InstanceBundle(schema: _migrationsOf(schema), functions: _functionsOf(functions));
  }
  throw const InstanceBundleUnusable('the file holds no schema and no functions');
}

/// The migrations of a bundle, in the order the file has them.
List<InstanceMigration> _migrationsOf(List<Object?> schema) => [
  for (final m in schema) (name: (m as Map)['name'] as String, sql: m['sql'] as String),
];

/// The server functions of a bundle with their sources.
List<InstanceFunction> _functionsOf(List<Object?> functions) => [
  for (final f in functions)
    (
      slug: (f as Map)['slug'] as String,
      verifyJwt: f['verifyJwt'] as bool? ?? true,
      files: [
        for (final file in f['files'] as List)
          (name: (file as Map)['name'] as String, content: file['content'] as String),
      ],
    ),
];
