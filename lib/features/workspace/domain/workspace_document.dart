import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
// SPDX-License-Identifier: AGPL-3.0-or-later

/// What stops a new entry of the document library from being filed.
enum DocumentLinkProblem { titleMissing, linkNotHttps }

/// The problems of a new entry titled [title] that links to [url]: it needs a
/// title, and its link is an https one. The form says each under its field.
Set<DocumentLinkProblem> documentLinkProblems({
  required String title,
  required String url,
}) => {
  if (title.trim().isEmpty) DocumentLinkProblem.titleMissing,
  if (!url.trim().startsWith('https://')) DocumentLinkProblem.linkNotHttps,
};

/// #4418 -- the system a library entry links into, decoded once; any other
/// value is a plain [link].
enum DocumentProvider {
  gdrive('gdrive'),
  onedrive('onedrive'),
  sharepoint('sharepoint'),
  dropbox('dropbox'),
  nextcloud('nextcloud'),
  link('link');

  const DocumentProvider(this.wire);

  /// The name the server stores.
  final String wire;

  /// [raw] as this app reads it; anything else is a plain [link].
  static DocumentProvider fromWire(String? raw) {
    for (final p in values) {
      if (p.wire == raw) return p;
    }
    return link;
  }
}

/// #4418 -- the shelf a library entry is filed on, decoded once; any other
/// value is [other].
enum DocumentCategory {
  statutes('statutes'),
  guides('guides'),
  finance('finance'),
  minutes('minutes'),
  other('other');

  const DocumentCategory(this.wire);

  /// The name the server stores.
  final String wire;

  /// [raw] as this app reads it; anything else is [other].
  static DocumentCategory fromWire(String? raw) {
    for (final c in values) {
      if (c.wire == raw) return c;
    }
    return other;
  }
}

/// #4418 -- the lowest role that reads a library entry.
enum DocumentAudience {
  member('member'),
  admin('admin'),
  owner('owner');

  const DocumentAudience(this.wire);

  /// The name the server stores.
  final String wire;

  /// [raw] as this app reads it; null: an audience it does not know.
  static DocumentAudience? fromWire(String? raw) {
    for (final a in values) {
      if (a.wire == raw) return a;
    }
    return null;
  }
}

/// One entry of the workspace document library (#500, 0099): a LINK to
/// a document living in whatever system the workspace already uses.
/// The provider only decides the icon and the wording — authentication
/// is the linked system's own business, in the browser.
class WorkspaceDocument implements SystemStamped {
  const WorkspaceDocument({
    required this.id,
    required this.workspaceId,
    required this.title,
    this.category = 'other',
    this.provider = 'link',
    required this.url,
    this.minRole = 'member',
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  final String id;
  final String workspaceId;
  final String title;

  /// 'statutes' | 'guides' | 'finance' | 'minutes' | 'other'.
  final String category;

  /// 'gdrive' | 'onedrive' | 'sharepoint' | 'dropbox' | 'nextcloud' |
  /// 'link'.
  final String provider;

  final String url;

  /// Who sees it: 'member' (everyone) | 'admin' | 'owner'. The server
  /// enforces this in RLS; the client mirrors it for honest UI.
  final String minRole;

  static const List<String> categories = [
    'statutes',
    'guides',
    'finance',
    'minutes',
    'other',
  ];

  static const List<String> providers = [
    'gdrive',
    'onedrive',
    'sharepoint',
    'dropbox',
    'nextcloud',
    'link',
  ];

  static final List<String> roles = [
    for (final a in DocumentAudience.values) a.wire,
  ];

  factory WorkspaceDocument.fromRow(Map<String, dynamic> row) =>
      WorkspaceDocument(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        workspaceId: row['workspace_id'] as String,
        title: row['title'] as String,
        category: row['category'] as String? ?? 'other',
        provider: row['provider'] as String? ?? 'link',
        url: row['url'] as String,
        minRole: row['min_role'] as String? ?? 'member',
      );
}
