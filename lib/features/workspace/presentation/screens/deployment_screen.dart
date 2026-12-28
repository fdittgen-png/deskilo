// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/deploy_configuration.dart';
import '../../domain/configuration_refusal.dart';
import '../../domain/deployment.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/deployment_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/configuration_refusals_dialog.dart';
import '../widgets/deployment_preview_task.dart';

/// #990 — the deployment between the two sides of a pair.
///
/// The direction is the side you stand on: from the dev the button
/// says *Deploy to PROD*, from the prod *Deploy to DEV*. The list is
/// the server's entity registry; ticking one ticks what it requires.
/// Nothing moves before a preview said what would change, and every
/// deployment lands in the journal with a way back.
class DeploymentScreen extends ConsumerStatefulWidget {
  const DeploymentScreen({super.key});

  @override
  ConsumerState<DeploymentScreen> createState() => _DeploymentScreenState();
}

class _DeploymentScreenState extends ConsumerState<DeploymentScreen> {
  List<DeployableEntity>? _registry;
  List<Deployment> _journal = const [];
  final Set<String> _selected = {};
  bool _busy = false;
  bool _loaded = false;

  /// #4795 -- why the registry or the journal could not be read; the page says it with its "Try again".
  Object? _readError;

  Future<void> _load(Workspace workspace) async {
    ({List<DeployableEntity> registry, List<Deployment> journal})? board;
    Object? failure;
    try {
      board = await ref.read(deploymentsProvider).board(workspace.pairId);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('workspace', 'deployment board read failed', error: e, stackTrace: st);
      failure = e;
    }
    if (!mounted) return;
    setState(() {
      if (board != null) {
        _registry = board.registry;
        _journal = board.journal;
      }
      _readError = failure;
    });
  }

  Workspace? _twinOf(Workspace workspace) => (ref
              .watch(myWorkspacesProvider)
              .value ??
          const <Workspace>[])
      .where((w) => w.pairId == workspace.pairId && w.id != workspace.id)
      .firstOrNull;

  void _toggle(String key, bool on) {
    // #1449 — the tick rule is application/deploy_configuration.dart's:
    // ticking one ticks what it requires, unticking one unticks
    // everything that required it, transitively.
    final next = selectionAfter(
      selected: _selected,
      registry: _registry ?? const [],
      key: key,
      on: on,
    );
    setState(() {
      _selected
        ..clear()
        ..addAll(next);
    });
  }

  Future<void> _previewAndDeploy(Workspace from, Workspace to) async {
    final l10n = context.l10n;
    final deployments = ref.read(deploymentsProvider);
    setState(() => _busy = true);
    // #1449 — the previewed deployment carries the entities it was
    // computed for, so the deploy below writes what was SHOWN and not
    // whatever the ticks became meanwhile.
    PreviewedDeployment? previewed;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'deployment preview failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        previewed = await deployments.examine(
          fromWorkspaceId: from.id,
          toWorkspaceId: to.id,
          selection: _selected,
          registry: _registry ?? const [],
        );
      },
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok || previewed == null) return;
    final entities = previewed!.entities;
    // #4795 -- the preview is a short task: a dialog at the desk, a sheet on a phone; its list scrolls and its
    // buttons stay in sight (#1006: seventeen entities do not fit a phone).
    final confirmed = await showTask<bool>(
      context,
      size: TaskSize.short,
      builder: (context) => DeploymentPreviewTask(
        preview: previewed!.preview,
        target: to,
        notApplicable: _selected.contains('features')
            ? featuresLostInCountry(
                resolveEnabledFeatures(from.featureFlags),
                to.countryCode,
              )
            : const [],
      ),
    );
    if (confirmed != true || !mounted) return;
    // #1006 — the last word: which side is written, and that it is this one.
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(to.isDevelopment
            ? (l10n.deploymentConfirmTitleDev)
            : (l10n.deploymentConfirmTitleProd)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.deploymentConfirmBody),
            const FormGap(),
            Text(entities.map((e) => deploymentEntityName(l10n, e)).join(', ')),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('deploy-final-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('deploy-final-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.deploymentConfirm),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    var refused = const <ConfigurationRefusal>[];
    final deployed = await runGuarded(
      context,
      domain: 'workspace',
      message: 'deployment failed',
      errorText: l10n.workspaceGenericError,
      action: () async => refused = (await deployments.apply(previewed!)).refused,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!deployed) return;
    AppSnack.success(
        context, l10n.deploymentDone);
    ref.invalidate(myWorkspacesProvider);
    await _load(from);
    if (!mounted) return;
    // What stayed out, with the way to its page: the side that was written is the business the person stands in.
    final route = await showConfigurationRefusals(context, refused, ConfigurationOrigin.template);
    if (route != null && mounted) unawaited(context.push<void>(route));
  }

  Future<void> _rollback(Workspace from, Deployment deployment) async {
    final l10n = context.l10n;
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'deployment rollback failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref.read(deploymentsProvider).rollBack(deployment.id),
    );
    if (!ok || !mounted) return;
    AppSnack.success(
        context, l10n.deploymentRolledBack);
    await _load(from);
  }

  /// #998 — grouped: configuration, master data, reports; each group one section of the page.
  List<PageSection> _entitySections(
    List<DeployableEntity> registry, {
    required Workspace? twin,
    required bool allowed,
  }) {
    final l10n = context.l10n;
    return [
      for (final (kind, label) in [
        ('configuration', l10n.deploymentKindConfiguration),
        ('master_data', l10n.deploymentKindMasterData),
        ('reports', l10n.deploymentKindReports),
      ])
        if (registry.any((e) => e.kind == kind))
          PageSection(
            id: kind,
            title: label,
            children: [
              for (final entity in registry.where((e) => e.kind == kind))
                CheckboxListTile(
                  key: ValueKey('deploy-entity-${entity.key}'),
                  value: _selected.contains(entity.key),
                  title: Text(deploymentEntityName(l10n, entity.key)),
                  subtitle: entity.requires.isEmpty
                      ? null
                      : Text(
                          l10n.deploymentRequiresList(
                            entity.requires
                                .map((r) => deploymentEntityName(l10n, r))
                                .join(', '),
                          ),
                        ),
                  onChanged: _busy || twin == null || !allowed
                      ? null
                      : (v) => _toggle(entity.key, v ?? false),
                ),
            ],
          ),
    ];
  }

  /// The journal of the pair, newest first; the newest one that still stands can be taken back.
  PageSection _journalSection(Workspace workspace, {required bool allowed}) {
    final l10n = context.l10n;
    return PageSection(
      id: 'journal',
      title: l10n.deploymentJournal,
      padded: _journal.isEmpty,
      children: [
        if (_journal.isEmpty)
          Text(
            l10n.deploymentJournalEmpty,
            key: const ValueKey('deploy-journal-empty'),
          ),
        for (final (index, d) in _journal.indexed)
          ListTile(
            key: ValueKey('deploy-journal-${d.id}'),
            leading: Icon(d.direction == DeploymentDirection.devToProd
                ? Icons.arrow_upward
                : Icons.arrow_downward),
            title: Text(
              '${d.direction == DeploymentDirection.devToProd ? (l10n.deploymentDirectionToProd) : (l10n.deploymentDirectionToDev)}'
              ' · ${d.entities.map((e) => deploymentEntityName(l10n, e)).join(', ')}',
            ),
            subtitle: Text([
              if (d.actorName.isNotEmpty) d.actorName,
              if (d.createdAt != null)
                // #2352 — the reader's clock, never the raw UTC instant.
                appFormatOf(context).dateTime(d.createdAt!),
              if (d.isRolledBack) l10n.deploymentRolledBackLabel,
            ].join(' · ')),
            trailing: index == 0 && !d.isRolledBack && allowed
                ? TextButton(
                    key: ValueKey('deploy-rollback-${d.id}'),
                    onPressed: _busy ? null : () => _rollback(workspace, d),
                    child: Text(l10n.deploymentRollback),
                  )
                : null,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final title = l10n.deploymentTitle;
    if (workspace == null) {
      return Scaffold(appBar: pageBar(context, title: title), body: const LoadingView());
    }
    if (!_loaded) {
      _loaded = true;
      unawaited(Future<void>.microtask(() => _load(workspace)));
    }
    final twin = _twinOf(workspace);
    final perms = ref.watch(myPermissionsProvider);
    // #1006 — the deployment is always INTO the side you stand on: the
    // twin is the source, this workspace the target. Nothing can be
    // pushed onto the other side by mistake.
    final toProd = !workspace.isDevelopment;
    final allowed = toProd
        ? perms.contains(WorkspacePermission.deployToProd)
        : perms.contains(WorkspacePermission.deployToDev);
    final from = twin;
    final to = workspace;
    final registry = _registry;
    final theme = Theme.of(context);
    final readError = _readError;
    return Scaffold(
      appBar: pageBar(context,
        title: title,
        // #1022 — the screen's own symbol: a deployment writes
        // the side you stand on, and the guide says so first.
        actions: [
          HelpDot(
            l10n.helpTopicDeployment,
            anchor: HelpAnchor.advancedDeploy,
          ),
        ],
      ),
      // #4795 -- a sectioned page: each group's name beside its ticks at the desk, above them on a phone; the one
      // main action pinned under the page (at the end of its width at the desk, the bottom bar on a phone).
      body: registry == null
          ? readError == null
              ? const LoadingView()
              : Padding(
                  padding: AppSpacing.gutterAll,
                  child: ReadFailureBanner(
                    key: const ValueKey('deploy-read-failed'),
                    error: readError,
                    onRetry: () => unawaited(_load(workspace)),
                  ),
                )
          : SectionedPage(
              key: const ValueKey('deploy-list'),
              id: 'deploy',
              header: [
                Text(
                  workspace.isDevelopment
                      ? (l10n.deploymentIntroFromProd)
                      : (l10n.deploymentIntroFromDev),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const FormGap.small(),
                if (twin == null)
                  InlineBanner(
                    key: const ValueKey('deploy-no-twin'),
                    icon: Icons.info_outline,
                    text: l10n.deploymentNoTwin,
                  ),
                if (!allowed)
                  InlineBanner(
                    key: const ValueKey('deploy-not-allowed'),
                    icon: Icons.lock_outline,
                    text: toProd
                        ? (l10n.deploymentNeedsProdPermission)
                        : (l10n.deploymentNeedsDevPermission),
                  ),
                const FormGap(),
              ],
              sections: [
                ..._entitySections(registry, twin: twin, allowed: allowed),
                _journalSection(workspace, allowed: allowed),
              ],
              actions: [
                FilledButton.icon(
                  key: const ValueKey('deploy-preview'),
                  onPressed: _busy ||
                          from == null ||
                          !allowed ||
                          _selected.isEmpty
                      ? null
                      : () => _previewAndDeploy(from, to),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(workspace.isDevelopment
                      ? (l10n.deploymentPullFromProd)
                      : (l10n.deploymentPullFromDev)),
                ),
              ],
            ),
    );
  }
}
