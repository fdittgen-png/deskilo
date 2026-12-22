// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — one place that answers *does anything need me?*
//
// `docs/ux/DECISION_SURFACE.md` is the design pass this implements. Its
// rule decides what may appear:
//
//   A line appears here only when a person must decide or act. A number
//   nobody can act on is information, and information belongs to the
//   screen that owns it.
//
// So there is no occupancy here, no balance, no unread count: the
// inventory in that document lists every kind of work that is in, from the
// feature that owns it, and every one left out with its reason. The page
// says how much waits, then one heading per kind of work with its count.
//
// **It sits beside the alerts face rather than replacing it.** The
// document asks the product whether replacing is right — two places
// that rank the same requests will disagree the week somebody adds a
// row to one of them — and says it is a decision to take deliberately
// rather than by implication. Behind a Platform flag that is OFF by
// default, nothing changes for anybody until an owner asks for it, and
// the question stays open.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../domain/attention.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/attention_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/attention_lines.dart';
import '../widgets/setup_resume_banner.dart';

/// The page What needs you: the setup still to resume, then the list of the
/// work waiting for the person, the answer "nothing needs you" when every
/// part answered nothing, or what could not be read.
class AttentionScreen extends ConsumerWidget {
  const AttentionScreen({super.key});

  /// The key of the answer "nothing needs you".
  static const emptyKey = Key('attention-empty');

  /// The key of the list, its summary and its headed lines.
  static const listKey = Key('attention-list');

  /// The key of the row of the [index]-th line of the ranked list.
  static Key rowKeyFor(int index) => AttentionSections.rowKeyFor(index);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(shownAttentionProvider);
    // #2869 — an unfinished setup is the first thing a configurer attends to.
    final setup = setupResumeBannerFor(
        ref, ref.watch(currentWorkspaceProvider).value?.id,
        configures: ref.watch(myPermissionsProvider)
            .contains(WorkspacePermission.manageConfiguration));

    final body = AsyncReadBody<List<Attention>>(
      value: items,
      onRetry: () => ref.invalidate(attentionProvider),
      data: (list) => list.isEmpty
          // The empty state is an ANSWER, not an absence: it says
          // nothing needs you and gets out of the way, rather than
          // leaving an empty list to interpret. A failed read is not
          // this answer (#3061): it has its own, with a retry.
          ? EmptyState(
              key: emptyKey,
              icon: Icons.check_circle_outline,
              title: l10n.decisionSurfaceEmpty,
              subtitle: l10n.decisionSurfaceEmptyDetail,
            )
          // The work under one heading per kind, in the rank's order, with
          // the summary above: the same lines at every width, since a
          // heading of a kind has no place in a table's rows.
          : AttentionSections(key: listKey, lines: list),
    );
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.featureDecisionSurfaceTitle,
        actions: [
          HelpDot(
            l10n.featureDecisionSurfaceTitle,
            anchor: HelpAnchor.collaborateAttention,
          ),
        ],
      ),
      body: Padding(
        padding: AppSpacing.gutterAll,
        child: setup == null
            ? body
            : Column(children: [
                setup,
                const FormGap(),
                Expanded(child: body),
              ]),
      ),
    );
  }
}
