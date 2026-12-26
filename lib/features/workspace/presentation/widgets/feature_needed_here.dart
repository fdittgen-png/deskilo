// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a button says while a function it needs is switched off, and the way to switch it on without leaving the page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart' show NeededFunctionButton;
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_roles_providers.dart';
import '../../providers/workspace_schema_providers.dart';
import '../feature_names.dart';
import 'feature_switch_flow.dart';
import 'switched_off_notice.dart' show rightsRead;

/// A [button] that needs [feature]. While that is on, there is the button and nothing else. While it is off the button is
/// inactive and a sentence under it names the function: with "Switch it on" for whoever may switch functions, and with who
/// can do it for everybody else.
class FeatureNeededHere extends ConsumerStatefulWidget {
  const FeatureNeededHere({super.key, required this.feature, required this.button, this.align = CrossAxisAlignment.start});

  /// The function the button needs.
  final WorkspaceFeature feature;
  final NeededFunctionButton button;

  /// Where the button and its words stand: at the start, at the end as in a form, or over the whole width.
  final CrossAxisAlignment align;

  @override
  ConsumerState<FeatureNeededHere> createState() => _FeatureNeededHereState();
}

class _FeatureNeededHereState extends ConsumerState<FeatureNeededHere> {
  /// Whether the switch is being written: a second press would ask a second time.
  bool _switching = false;

  /// The business as it was last read, for the words while it is read again.
  Workspace? _read;

  /// Switches [off] on through the one flow of every switch, which asks what has to be asked and says what became of it.
  Future<void> _switchOn(Workspace workspace, WorkspaceFeature off) async {
    setState(() => _switching = true);
    try {
      await switchWorkspaceFeature(context, ref, workspace: workspace, feature: off, value: true);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settled = ref.watch(currentWorkspaceProvider).settled;
    // while it is read again the words stay as they were, so that the button does not come alive for a moment
    final workspace = _read = settled ?? _read;
    // nothing is said to be off before the business is read
    final ready = workspace == null || ref.watch(enabledFeaturesSyncProvider).contains(widget.feature);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.align,
      children: [
        // always the first child, so that a button keeps its state when the sentence comes and goes
        widget.button(context, ready: ready),
        if (!ready) _sentence(context, workspace, maySwitchNow: settled != null && !_switching),
      ],
    );
  }

  /// What is needed and who can switch it on; the switch waits unless [maySwitchNow], so that it is never written for a
  /// business that was left.
  Widget _sentence(BuildContext context, Workspace workspace, {required bool maySwitchNow}) {
    final l10n = context.l10n;
    // a function stored on beneath another that is off reads "On" in Features: the one to switch on is the one it needs
    final off = switchKeepingOff(
      resolveEnabledFeatures(workspace.featureFlags),
      widget.feature,
      withoutNeeds: needsLeftOut(workspace.featureFlags, ref.watch(currentWorkspaceSchemaProvider)),
    );
    final may = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageConfiguration);
    final askOther = !may &&
        rightsRead(
          memberRead: ref.watch(myMemberProvider).settled != null,
          rolesLoading: ref.watch(workspaceRoleAssignmentsProvider).isLoading,
        );
    final atEnd = widget.align == CrossAxisAlignment.end;
    final side = atEnd ? TextAlign.end : TextAlign.start;
    final style = Theme.of(context).textTheme.bodySmall;
    return Wrap(
      key: ValueKey('feature-needed-here-${widget.feature.name}'),
      alignment: atEnd ? WrapAlignment.end : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Semantics(
          // it may come instead of an error, after a press
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: atEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(l10n.featureNeededHere(featureName(l10n, off)), textAlign: side, style: style),
              if (askOther) Text(l10n.featureNeededWho(l10n.permManageConfiguration), textAlign: side, style: style),
            ],
          ),
        ),
        if (may)
          TextButton(
            key: ValueKey('feature-needed-switch-on-${widget.feature.name}'),
            onPressed: maySwitchNow ? () => _switchOn(workspace, off) : null,
            child: Text(l10n.closedPageSwitchOn),
          ),
      ],
    );
  }
}
