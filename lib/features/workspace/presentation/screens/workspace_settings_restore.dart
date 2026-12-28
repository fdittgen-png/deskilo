// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/files/picked_file_limits.dart';
import '../../../../core/files/picked_file_read.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/retention_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/setup_journey_save.dart';
import '../../application/toggle_workspace_feature.dart';
import '../../application/workspace_backup_commands.dart';
import '../../domain/configuration_refusal.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_import.dart';
import '../../domain/workspace_permission.dart';
import '../../domain/workspace_xml.dart';
import '../../domain/workspace_xml_configuration.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/configuration_left_list.dart';
import '../widgets/configuration_refusals_dialog.dart';
import '../widgets/configuration_transfer_prompt.dart';
import '../widgets/reset_confirm_dialog.dart';
import 'workspace_settings_backup.dart';
import 'workspace_settings_host.dart';

/// #2494 — the two settings tools that replace data: the XML restore
/// (#165) and the workspace reset (0039). A failed restore is reported
/// by the screen, which knows how far [XmlImportProgress] got.
class WorkspaceSettingsRestore {
  const WorkspaceSettingsRestore(this.host);

  final WorkspaceSettingsHost host;

  BuildContext get context => host.context;
  WidgetRef get ref => host.ref;

  /// Irreversible workspace reset (0039): a destructive dialog that unlocks
  /// its confirm button only once the owner types the exact confirmation
  /// phrase ("I agree"), then wipes all transactions + the floor plan while
  /// keeping settings and members.
  Future<void> resetWorkspace(Workspace workspace) async {
    final context = this.context;
    final l10n = context.l10n;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (_) => ResetConfirmDialog(
        phrase: l10n.workspaceResetConfirmPhrase,
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await host.runTool('workspace reset failed', () async {
      try {
        await resetWorkspaceData(ref, workspace.id);
      } on Object catch (e, st) {
        // #2571 — the books still under retention: the server deleted
        // nothing and says until when, under which rule, or which hold.
        final kept = retentionRefusalOf(e);
        if (kept == null) Error.throwWithStackTrace(e, st);
        TraceLogger.instance.warn('workspace', 'workspace reset refused by retention', error: e, stackTrace: st);
        if (context.mounted) {
          final locale = Localizations.localeOf(context).toLanguageTag();
          AppSnack.error(context, l10n.retentionResetRefused(retentionAssessmentText(l10n, kept, locale)));
        }
        return;
      }
      refreshAfterReset(ref);
      if (!context.mounted) return;
      AppSnack.success(
        context,
        l10n.workspaceResetDone,
      );
    });
  }

  /// Owner-only XML import (#165): pick file → parse (typed errors) →
  /// client-side placement validation → preview + destructive confirm →
  /// transactional replace via the import RPC, settings via the existing
  /// owner writers. Throws what the server refused; [progress] says how
  /// far it got.
  ///
  /// #3818 — [dropped] is a file dropped on the tool instead of picked:
  /// it goes through the same parse, the same checks and the same
  /// confirmation; a drop never restores directly.
  Future<void> importXml(
    Workspace workspace,
    XmlImportProgress progress, {
    XFile? dropped,
  }) async {
    final context = this.context;
    final read = await _readFile(dropped);
    if (read == null) return;
    final (content, data) = read;
    final choice = await _configurationChoice(data);
    if (choice == null) return;
    if (!await _confirm(data, choice, await _leftOut(workspace, data, choice))) return;
    if (!context.mounted) return;

    final (:planKept, :refused) =
        await _applyConfigurationAndPlan(workspace, data, choice, progress);
    final (:brandRefused, :whole) = await host.applyImportedSettings(
        workspace, data, progress,
        switchTransferOn: choice.switchOn, profileXml: content);
    // #2868 — the file's <profile> becomes the space's setup journey (#3713: with the settings, when written whole).
    if (!whole) await saveImportedSetupProfile(ref, workspaceId: workspace.id, xml: content);
    refreshImported(ref, configuration: choice.apply);
    if (!context.mounted) return;
    // Re-seed the form so the imported settings show immediately.
    host.reseed();
    _announce(data, brandRefused: brandRefused, planKept: planKept);
    // #4028 — what the file could not bring here, said where it is read.
    final route = await showConfigurationRefusals(context, refused, ConfigurationOrigin.file);
    if (route != null && context.mounted) unawaited(context.push<void>(route));
  }

  /// The picked file, parsed and placement-checked; null when cancelled
  /// or refused (the refusal already told).
  Future<(String, WorkspaceXmlData)?> _readFile(XFile? dropped) async {
    final context = this.context;
    final l10n = context.l10n;
    final file = dropped ?? await ref.read(filePickerProvider)(_xmlTypes(l10n));
    if (file == null) return null; // cancelled
    if (!context.mounted) return null;
    // The export declares UTF-8 (#164); a file over the limit is not read.
    final maxBytes =
        ref.read(pickedFileLimitProvider(PickedFileKind.workspaceRestore));
    final content =
        await contentOrSay(context, readPickedText(file, maxBytes: maxBytes));
    if (content == null || !context.mounted) return null;

    final WorkspaceXmlData data;
    try {
      data = parseWorkspaceXml(content);
    } on WorkspaceXmlException catch (e, st) {
      TraceLogger.instance.error(
          'workspace', 'workspace XML import rejected: ${e.detail}',
          error: e, stackTrace: st);
      if (!context.mounted) return null;
      AppSnack.error(context, _xmlErrorMessage(l10n, e.error));
      return null;
    }

    // The editor's placement rules (spec §10) gate the preview: a file
    // whose plan the editor could never have drawn is rejected here.
    final invalid = validateWorkspaceXmlPlan(data);
    if (invalid != null) {
      TraceLogger.instance.error(
          'workspace',
          'workspace XML import plan invalid '
          '(${invalid.problem.name}): ${invalid.detail}');
      if (!context.mounted) return null;
      AppSnack.error(
        context,
        l10n.workspaceXmlErrorInvalidPlan,
      );
      return null;
    }
    return (content, data);
  }

  // Acronym identical in every locale (IBAN precedent, #155); the key
  // exists so the parity gate covers the whole set.
  static XTypeGroup _xmlTypes(AppLocalizations l10n) => XTypeGroup(
    label: l10n.workspaceXmlFileTypeLabel,
    extensions: const ['xml'],
    mimeTypes: const ['application/xml', 'text/xml'],
  );

  /// #3818 — [child] (the restore tool) also takes a workspace file
  /// dropped onto it, handed to [onFile] — the screen's import, which
  /// asks the same destructive confirmation as the picker path.
  Widget dropZone({
    required Widget child,
    required Future<void> Function(XFile file) onFile,
    required bool enabled,
  }) => FileDropZone(
    typeGroup: _xmlTypes(context.l10n),
    onFile: onFile,
    enabled: enabled,
    child: child,
  );

  bool _transferOn() => ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.configurationTransfer);

  /// #916 — the configuration section applies when the feature is on;
  /// a v1/v2 file has none. #2331 — with the feature off it is no
  /// longer skipped in silence: the owner is asked first, and may
  /// switch the feature on for this import. Null when the owner
  /// cancelled.
  Future<({bool apply, bool switchOn})?> _configurationChoice(
      WorkspaceXmlData data) async {
    final context = this.context;
    final configuration = data.configuration;
    var switchTransferOn = false;
    if (configuration != null && !_transferOn()) {
      final choice = await askConfigurationTransfer(context,
          maySwitchOn: ref
              .read(myPermissionsProvider)
              .contains(WorkspacePermission.manageConfiguration));
      if (choice == null || !context.mounted) return null;
      switchTransferOn = choice;
    }
    return (
      apply: configuration != null && (switchTransferOn || _transferOn()),
      switchOn: switchTransferOn,
    );
  }

  /// What the configuration of the file would leave out here, read before anything is changed. Nothing while the
  /// transfer is still off, and nothing where the server does not answer: the result says it afterwards.
  Future<List<ConfigurationRefusal>> _leftOut(
      Workspace workspace, WorkspaceXmlData data, ({bool apply, bool switchOn}) choice) async {
    final configuration = data.configuration;
    if (!choice.apply || choice.switchOn || configuration == null) return const [];
    try {
      return await previewWorkspaceConfiguration(ref, workspace.id, configuration);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('workspace', 'preview of a configuration file not read', error: e, stackTrace: st);
      return const [];
    }
  }

  /// The preview and its destructive confirm, with what stays out ([left]); true when confirmed.
  Future<bool> _confirm(
      WorkspaceXmlData data, ({bool apply, bool switchOn}) choice, List<ConfigurationRefusal> left) async {
    if (!context.mounted) return false;
    final l10n = context.l10n;
    final counts = workspaceXmlPlanCounts(data);
    final configuration = data.configuration;
    final configurationCount = choice.apply && configuration != null
        ? configurationCounts(configuration)
        : null;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(scrollable: true,
          title: Text(l10n.workspaceXmlImportPreviewTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.workspaceXmlImportPreviewCounts(counts.levels,
                        counts.offices, counts.desks, counts.seats),
              ),
              // #180 — own additive line: the four-count key keeps its
              // placeholders untouched across all locales.
              Text(
                l10n.workspaceXmlImportPreviewAccessories(
                        counts.accessories),
              ),
              if (configurationCount != null)
                Text(
                  l10n.workspaceXmlImportPreviewConfiguration(
                          configurationCount.settings,
                          configurationCount.tables,
                          configurationCount.rows),
                ),
              if (configurationCount != null)
                Text(
                  l10n.configurationPreviewStays,
                  key: const ValueKey('restore-preview-stays'),
                ),
              if (left.isNotEmpty)
                ConfigurationLeftList(
                  key: const ValueKey('restore-preview-left'),
                  refused: left,
                  origin: ConfigurationOrigin.file,
                ),
              if (configuration != null && !choice.apply)
                Text(l10n
                    .workspaceXmlImportPreviewConfigurationSkipped),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.workspaceXmlImportPreviewWarning,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('workspaceXmlImportCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              key: const Key('workspaceXmlImportConfirm'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                  l10n.workspaceXmlImportConfirm),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  /// #916 — the configuration first: it has no reservation hazard and
  /// must land even when the plan below is refused. [planKept] when the
  /// plan was kept because the space has reservations; [refused] what the
  /// configuration left out (#4028).
  Future<({bool planKept, List<ConfigurationRefusal> refused})> _applyConfigurationAndPlan(
    Workspace workspace,
    WorkspaceXmlData data,
    ({bool apply, bool switchOn}) choice,
    XmlImportProgress progress,
  ) async {
    if (choice.switchOn) {
      await toggleWorkspaceFeature(ref,
          workspace: workspace,
          feature: WorkspaceFeature.configurationTransfer,
          value: true);
    }
    final configuration = data.configuration;
    var refused = const <ConfigurationRefusal>[];
    if (choice.apply && configuration != null) {
      refused = await importWorkspaceConfiguration(ref, workspace.id, configuration);
      progress.anythingApplied = true;
    }
    // The floor plan is the step that can refuse (owner check,
    // reservations). With a configuration already applied the refusal
    // is reported as "plan kept", not as a failure.
    final planKept = await importWorkspaceFloorPlan(ref, workspace.id, data,
        keepOnReservations: choice.apply);
    if (!planKept) progress.anythingApplied = true;
    if (choice.apply && configuration != null) {
      refused = [...refused, ...await importPlaceLists(ref, workspace.id, configuration)];
    }
    return (planKept: planKept, refused: refused);
  }

  /// The outcome on screen: a refused brand colour, then what landed.
  void _announce(WorkspaceXmlData data,
      {required String brandRefused, required bool planKept}) {
    final l10n = context.l10n;
    if (brandRefused.isNotEmpty) {
      AppSnack.error(
        context,
        l10n.brandColorRefused(data.settings.brandColor ?? '', brandRefused),
      );
    }
    if (planKept) {
      AppSnack.info(
        context,
        l10n.workspaceXmlImportConfigurationOnly,
      );
    } else {
      AppSnack.success(
        context,
        l10n.workspaceXmlImportSuccess,
      );
    }
  }

  /// User-facing message for a typed parse failure (#164/#165). The
  /// technical [WorkspaceXmlException.detail] goes to the trace log only.
  String _xmlErrorMessage(AppLocalizations l10n, WorkspaceXmlError error) =>
      switch (error) {
        WorkspaceXmlError.malformed =>
          l10n.workspaceXmlErrorMalformed,
        WorkspaceXmlError.wrongRoot => l10n.workspaceXmlErrorWrongRoot,
        WorkspaceXmlError.unsupportedVersion =>
          l10n.workspaceXmlErrorUnsupportedVersion,
        WorkspaceXmlError.missingElement =>
          l10n.workspaceXmlErrorMissingElement,
        WorkspaceXmlError.missingAttribute =>
          l10n.workspaceXmlErrorMissingAttribute,
        WorkspaceXmlError.invalidValue =>
          l10n.workspaceXmlErrorInvalidValue,
      };
}
