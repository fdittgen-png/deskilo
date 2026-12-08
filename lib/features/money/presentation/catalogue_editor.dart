// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P3 -- an editor the catalogue page opens in place: the entries it edits, who may and under which features, how an
// entry is opened or a new one added, and how it stops or starts being offered. The app composes it where every feature is
// visible (lib/app/catalogue_editors.dart), so the money feature names no other feature's sheet.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../domain/use_catalogue.dart';

/// Opens [entry] of [workspaceId] in its sheet, or a new entry priced in [currency] when [entry] is null.
typedef CatalogueOpen = Future<void> Function(
  BuildContext context,
  WidgetRef ref,
  String workspaceId,
  String currency,
  CatalogueEntry? entry,
);

/// Offers [entry] of [workspaceId] again when [active], or no longer; the refusal in words, or null when done.
typedef CatalogueSetActive = Future<String?> Function(
  BuildContext context,
  WidgetRef ref,
  String workspaceId,
  CatalogueEntry entry, {
  required bool active,
});

/// An editor the catalogue opens in place for the entries of [owner].
class CatalogueEditor {
  const CatalogueEditor({
    required this.owner,
    required this.permission,
    required this.features,
    required this.addLabel,
    required this.open,
    required this.setActive,
  });

  final CatalogueOwner owner;

  /// The right that edits these entries, and the features that must be on.
  final WorkspacePermission permission;
  final List<WorkspaceFeature> features;

  /// The words of the action that adds an entry.
  final String Function(AppLocalizations l10n) addLabel;
  final CatalogueOpen open;
  final CatalogueSetActive setActive;

  /// Whether someone holding [held] edits here, with [on] the features in force.
  bool allows(Set<WorkspacePermission> held, Set<WorkspaceFeature> on) =>
      held.contains(permission) && features.every(on.contains);

  /// Whether [entry] is one of this editor's.
  bool edits(CatalogueEntry entry) => entry.owner == owner;
}
