// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the test side of a business holds, so that its owner knows whom they see there, and the switch that shows
// invented names instead: filming mode of this side alone.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../application/toggle_workspace_feature.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';

/// The three lines about what the test side [workspace] holds, and its switch for invented names.
class TestSideContents extends ConsumerStatefulWidget {
  const TestSideContents({required this.workspace, super.key});

  final Workspace workspace;

  @override
  ConsumerState<TestSideContents> createState() => _TestSideContentsState();
}

class _TestSideContentsState extends ConsumerState<TestSideContents> {
  bool _busy = false;

  /// Shows invented names on this side, or the real ones again.
  Future<void> _showInvented(bool on) async {
    setState(() => _busy = true);
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'invented names on the test side could not be switched',
      errorText: context.l10n.testSideInventedNamesFailed,
      action: () => toggleWorkspaceFeature(
        ref,
        workspace: widget.workspace,
        feature: WorkspaceFeature.recordingPrivacy,
        value: on,
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // a test side without a live side beside it was copied from nothing, so nothing is said about a copy
        if (widget.workspace.pairId.isNotEmpty)
          ListTile(
            key: const ValueKey('test-side-holds'),
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(l10n.testSideHoldsTitle),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                for (final line in [
                  l10n.testSideHoldsSetup,
                  l10n.testSideHoldsPeople,
                  l10n.testSideHoldsNobodyElse,
                ])
                  Text(line),
              ],
            ),
          ),
        SwitchListTile(
          key: const ValueKey('test-side-invented-names'),
          secondary: const Icon(Icons.theater_comedy_outlined),
          title: Text(l10n.testSideInventedNames),
          subtitle: Text(l10n.testSideInventedNamesHint),
          value: ref.watch(recordingPrivacyProvider),
          onChanged: _busy ? null : _showInvented,
        ),
      ],
    );
  }
}
