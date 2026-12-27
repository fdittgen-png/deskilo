// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C3 — My data › Personal information: my own records in each
// workspace my account names, one row per workspace. Each row asks its
// own workspace's host when the person taps Export, and says on its own
// what came of it: the file delivered through the platform's truthful
// delivery, or why nothing was exported, with Try again where asking again
// can help. One workspace that fails never reads as "all exported", and
// the personal part above is not touched.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/session/session_source.dart';
import '../../../core/text/collation.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/workspace_directory_providers.dart';
import '../application/workspace_exports.dart';
import '../domain/workspace_export.dart';
import '../providers/me_providers.dart';
import 'personal_data_card.dart';

/// The words for a workspace export that did not come.
String _workspaceExportProblem(
  AppLocalizations l10n,
  WorkspaceExportFailure failure,
) => switch (failure) {
  WorkspaceExportFailure.hostUnavailable => l10n.meDataWorkspaceHostUnavailable,
  WorkspaceExportFailure.disabled => l10n.meDataWorkspaceDisabled,
  WorkspaceExportFailure.forbidden => l10n.meDataWorkspaceForbidden,
  WorkspaceExportFailure.selfServiceOff => l10n.mePrivacySelfServiceOff,
  WorkspaceExportFailure.malformed => l10n.meDataWorkspaceMalformed,
  WorkspaceExportFailure.failed => l10n.meDataWorkspaceFailed,
};

class WorkspaceExportsCard extends ConsumerWidget {
  const WorkspaceExportsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final answer = ref.watch(myWorkspaceExportSourcesProvider);
    final sources = answer.value;
    final Widget body;
    if (answer.isLoading && !answer.hasValue) {
      body = const Padding(
        padding: EdgeInsets.all(MeSpace.s4),
        child: LinearProgressIndicator(
          key: ValueKey('me-data-workspaces-loading'),
        ),
      );
    } else if (answer.hasError) {
      body = ReadFailureBanner(
        key: const ValueKey('me-data-workspaces-failed'),
        error: answer.error!,
        retryKey: const ValueKey('me-data-workspaces-retry'),
        onRetry: () => ref.invalidate(personalWorkspaceRefsProvider),
      );
    } else if (sources == null || sources.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(MeSpace.s4),
        child: Text(
          l10n.meDataWorkspacesEmpty,
          key: const ValueKey('me-data-workspaces-empty'),
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: MeSpace.s1),
          // in the order the businesses have on every page of Me
          for (final source in [...sources]..sort((a, b) => compareNames(a.label ?? '', b.label ?? '')))
            _WorkspaceExportRow(
              key: ValueKey(
                'me-data-workspace-${source.installationId}:${source.workspaceId}',
              ),
              source: source,
            ),
        ],
      );
    }
    return Column(
      key: const ValueKey('me-data-workspaces'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.meDataWorkspacesTitle),
        FileScope(l10n.meDataWorkspacesScope),
        body,
      ],
    );
  }
}

/// One workspace: its name, Export, and what the last ask came to.
class _WorkspaceExportRow extends ConsumerStatefulWidget {
  const _WorkspaceExportRow({super.key, required this.source});

  final WorkspaceExportSource source;

  @override
  ConsumerState<_WorkspaceExportRow> createState() =>
      _WorkspaceExportRowState();
}

class _WorkspaceExportRowState extends ConsumerState<_WorkspaceExportRow> {
  bool _busy = false;
  WorkspaceExportOutcome? _last;

  String get _id =>
      '${widget.source.installationId}:${widget.source.workspaceId}';

  /// The signed-in account now; none once the row is gone.
  String? _principal() => mounted ? ref.read(sessionStateProvider).value : null;

  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _last = null;
    });
    // #4810 -- the button comes back whatever the export or its delivery does, a throw included
    try {
      final outcome = await ref
          .read(workspaceExportCommandProvider)
          .run(widget.source, principal: _principal);
      if (!mounted) return;
      setState(() => _last = outcome);
      if (outcome is WorkspaceExportReady) {
        await _deliver(outcome.export);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deliver(WorkspaceExport export) async {
    final delivery = await deliverFile(
      context,
      ref,
      bytes: export.bytes(),
      fileName: export.fileName,
    );
    if (!mounted) return;
    announceFileDelivery(context, delivery, retry: () => _deliver(export));
  }

  @override
  Widget build(BuildContext context) {
    // Watched, so the command and the account stream live while a row
    // may still be waiting for its host.
    ref
      ..watch(workspaceExportCommandProvider)
      ..watch(sessionStateProvider);
    final l10n = context.l10n, t = MeTokens.of(context);
    final label = widget.source.label, id = widget.source.workspaceId;
    final last = _last;
    final String? problem = switch (last) {
      WorkspaceExportNotDone(:final failure) => _workspaceExportProblem(
        l10n,
        failure,
      ),
      WorkspaceExportSuperseded() => l10n.meDataWorkspaceSuperseded,
      _ => null,
    };
    final retry = last is WorkspaceExportNotDone && last.failure.retryable;
    final name = label == null || label.isEmpty
        ? l10n.meDataWorkspaceUnnamed(id.substring(0, id.length.clamp(0, 8)))
        : label;
    final test = widget.source.hostedHere && ref.watch(myDevelopmentWorkspaceIdsProvider).contains(id);
    final hue = test ? AppEnvironmentColors.developmentOf(Theme.of(context).brightness) : t.sourceHueOf(id);
    return MeEntry(
      title: test ? '$name · ${l10n.profilesPairDev}' : name,
      hue: hue,
      face: test ? MeFace.sign(Icons.science_outlined, hue: hue) : BusinessFace(id: id, name: name, here: widget.source.hostedHere),
      lines: [
        if (_busy)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: MeSpace.s1),
            child: LinearProgressIndicator(
              key: ValueKey('me-data-workspace-busy-$_id'),
            ),
          ),
        if (problem != null)
          MeLineProblem(
            problem,
            key: ValueKey('me-data-workspace-problem-$_id'),
          ),
      ],
      // the one button there is asks for the file, and asks again where that can help
      button: OutlinedButton(
        key: ValueKey('me-data-workspace-${retry ? 'retry' : 'export'}-$_id'),
        onPressed: _busy ? null : _export,
        child: Text(retry ? l10n.commonRetry : l10n.meDataWorkspaceExport),
      ),
    );
  }
}
