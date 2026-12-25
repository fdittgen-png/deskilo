// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "What kind of business is it?": the tile that says it and the sheet that changes it. The sheet shows what the chosen kind
// switches on and off (business_kind_fields.dart, business_kind_lists.dart), and one yes writes the kind, the further
// kinds, the type of shop and the switches together; Cancel changes nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart' show TaskSize;
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/business_kind_commands.dart';
import '../../domain/business_kind_choice.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/workspace_providers.dart';
import 'business_kind_fields.dart';
import 'business_kind_group.dart';

/// The kind of business, one tap from changing it: shown to whoever may
/// change the workspace's configuration, in settings and on the setup
/// guide's first step.
class BusinessKindTile extends ConsumerWidget {
  const BusinessKindTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final may = ref
        .watch(myPermissionsProvider)
        .contains(WorkspacePermission.manageConfiguration);
    if (workspace == null || !may) return const SizedBox.shrink();
    final l10n = context.l10n;
    final profile = ref.watch(businessProfileProvider).value;
    return ListTile(
      key: const ValueKey('business-kind-tile'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.storefront_outlined),
      title: Text(l10n.settingLabelBusinessKind),
      subtitle: profile == null
          ? null
          : Text(
              [for (final k in profile.kinds) businessKindNameOrCode(l10n, k)]
                  .join(' · '),
            ),
      trailing: HelpDot(
        l10n.businessKindTitle,
        anchor: HelpAnchor.workspaceBusinessKind,
      ),
      onTap: () => _open(context, ref, workspace: workspace),
    );
  }

  /// Opens the chooser for [workspace]. Returns whether it saved.
  Future<bool> _open(
    BuildContext context,
    WidgetRef ref, {
    required Workspace workspace,
  }) async {
    final l10n = context.l10n;
    final kinds = await ref.read(businessKindsProvider.future);
    final current = await ref.read(businessProfileProvider.future);
    final floors = await ref.read(placesInUseProvider.future);
    if (!context.mounted) return false;
    final choice = BusinessKindChoice(
      kinds,
      workspace,
      kind: current.kind,
      more: current.moreKinds,
      shopType: current.shopType,
      floors: floors,
    );
    return showScopedFormSheet(
      context,
      size: TaskSize.review,
      (ref) => AppFormSheet(
        title: l10n.businessKindTitle,
        submitLabel: l10n.businessKindUse,
        submitKey: const ValueKey('business-kind-save'),
        onSubmit: () => _save(ref, l10n, choice),
        builder: (context, refresh) => businessKindFields(l10n, choice, refresh),
      ),
    );
  }

  /// Saves [choice]; null when saved, else what to say.
  Future<String?> _save(
    WidgetRef ref,
    AppLocalizations l10n,
    BusinessKindChoice choice,
  ) async {
    // #3730 — refused before anything is written: the app cannot write
    // what the chosen kind's profile means.
    final proposal = choice.proposal;
    if (!proposal.applicable) {
      return l10n.unknownWireKindFeatures(proposal.unknownKeys.length);
    }
    try {
      final outcome = await ref
          .read(businessKindCommandsProvider)
          .save(
            choice.workspace.id,
            moreKinds: choice.moreKinds,
            flags: choice.flags,
            raw: choice.raw,
            reviewed: choice.chosen,
            shopType: choice.newShopType,
          );
      // a refused write: the flags moved since this was opened (#3713: nothing saved; before 1170: the kind saved)
      if (outcome != BusinessKindOutcome.applied) {
        TraceLogger.instance.warn('workspace', 'business kind not saved whole (${outcome.name})');
        ref
          ..invalidate(currentSettingsProvider)
          ..invalidate(businessProfileProvider)
          ..invalidate(myWorkspacesProvider);
        return switch (outcome) {
          BusinessKindOutcome.flagsMoved => l10n.businessKindFlagsMoved,
          BusinessKindOutcome.shopTypeNotSaved => l10n.businessKindShopTypeNotSaved,
          _ => l10n.businessKindSavedFlagsRefused,
        };
      }
    } on BusinessKindProfileChanged catch (e, st) {
      TraceLogger.instance.warn(
        'workspace',
        'business kind profile changed after the review',
        error: e,
        stackTrace: st,
      );
      ref.invalidate(businessKindsProvider);
      return l10n.businessKindProfileChanged;
    } on Exception catch (e, st) {
      TraceLogger.instance.error(
        'workspace',
        'business kind not saved',
        error: e,
        stackTrace: st,
      );
      return l10n.processChangeFailed;
    }
    ref
      ..invalidate(currentSettingsProvider)
      ..invalidate(businessProfileProvider)
      ..invalidate(myWorkspacesProvider);
    try {
      await ref.read(myWorkspacesProvider.future);
    } on Exception catch (e, st) {
      TraceLogger.instance.warn(
        'workspace',
        'business kind features unconfirmed',
        error: e,
        stackTrace: st,
      );
      return l10n.featureChangeUnconfirmed;
    }
    return null;
  }
}
