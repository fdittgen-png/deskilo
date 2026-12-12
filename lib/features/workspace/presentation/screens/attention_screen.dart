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
// So there is no occupancy here, no balance, no unread count. Eight
// signals went in and four stayed out, and that ratio is the design: a
// surface that ranks everything ranks nothing.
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
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/attention.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../domain/workspace_readiness.dart';
import '../../providers/attention_providers.dart';
import '../../providers/workspace_providers.dart';
import '../feature_names.dart';
import '../widgets/local_setup_views.dart' show eventTypeWord;
import '../widgets/setup_resume_banner.dart';
import '../widgets/workspace_readiness_card.dart' show readinessAreaLabel;

class AttentionScreen extends ConsumerWidget {
  const AttentionScreen({super.key});

  static const emptyKey = Key('attention-empty');
  static const listKey = Key('attention-list');

  static Key rowKeyFor(int index) => ValueKey('attention-row-$index');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(attentionProvider);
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
          : ListView.builder(
              key: listKey,
              padding: AppSpacing.gutterAll,
              itemCount: list.length,
              itemBuilder: (context, index) =>
                  AttentionRow(key: rowKeyFor(index), item: list[index]),
            ),
    );
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.featureDecisionSurfaceTitle,
      ),
      body: setup == null
          ? body
          : Column(children: [
              Padding(padding: AppSpacing.gutterAll, child: setup),
              Expanded(child: body),
            ]),
    );
  }
}

/// One line: the decision as a sentence in the reader's language, and
/// since when (#2326 — the provider's keys are never printed).
///
/// The line IS the button — the design forbids a detail page between a
/// person and the decision — so a tap opens the screen where it is made.
/// #2583 — the overview shows the same lines.
class AttentionRow extends ConsumerWidget {
  const AttentionRow({super.key, required this.item});

  final Attention item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // English only where no localization is installed (a bare test app).
    final l10n = context.l10n;
    final since = appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(item.waitingSince));
    // #4825 -- a decision names its subject: who, how much, which day.
    final about = item.about;
    final waiting = l10n.attentionWaitingSince(since);
    final format = appFormatOf(context);
    final subtitle = about == null
        ? waiting
        : [
            ref.watch(memberNamesProvider).value?[about.memberId] ?? '',
            if (about.amountMinor case final amount?)
              format.moneyIn(ref.watch(currentWorkspaceProvider).value?.currencyCode).formatMinor(amount),
            if (about.on case final on?) format.dates(DateShape.date).format(format.wall(on)),
            waiting,
          ].where((part) => part.isNotEmpty).join(' · ');
    return ListTile(
      key: const ValueKey('attention-chevron-right'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(_iconFor(item.kind)),
      title: Text(_attentionTitle(l10n, item), style: theme.textTheme.bodyLarge),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(attentionRoute(item)),
    );
  }

  static IconData _iconFor(AttentionKind kind) => switch (kind) {
        AttentionKind.money => Icons.payments_outlined,
        AttentionKind.person => Icons.person_outline,
        AttentionKind.month => Icons.receipt_long_outlined,
        AttentionKind.instance => Icons.dns_outlined,
        AttentionKind.configuration => Icons.tune_outlined,
      };
}

/// The sentence a line reads, in the reader's language.
String _attentionTitle(AppLocalizations l10n, Attention item) =>
    switch (item.action) {
      AttentionAction.decide =>
        l10n.attentionDecide(eventTypeWord(l10n, item.subject)),
      AttentionAction.admit => l10n.attentionAdmit(item.count),
      AttentionAction.issue => l10n.attentionIssue(item.count),
      AttentionAction.setUp => l10n.attentionSetUp(
          readinessAreaLabel(l10n, readinessAreaOf(item.subject)),
        ),
      AttentionAction.setUpStep =>
        l10n.attentionSetUp(l10n.setupStepTitle(item.subject)),
      AttentionAction.unblock => l10n.attentionUnblock(
          item.count,
          featureName(
            l10n,
            WorkspaceFeature.values.asNameMap()[item.subject] ??
                WorkspaceFeature.values.first,
          ),
        ),
      AttentionAction.confirmLanguage => l10n.attentionConfirmDocumentLanguage,
      AttentionAction.reviewReversals =>
        l10n.attentionReviewReversals(item.count),
    };

/// Where a tap takes the person: the screen where that decision is made.
/// Each route's own redirect handles a feature or permission that is off.
@visibleForTesting
String attentionRoute(Attention item) =>
    item.route ??
    switch (item.action) {
      AttentionAction.decide => '/events',
      AttentionAction.admit => '/members',
      AttentionAction.issue => '/invoicing/wizard',
      AttentionAction.setUp => '/workspace-settings',
      AttentionAction.setUpStep => '/setup',
      AttentionAction.unblock => '/features',
      AttentionAction.confirmLanguage => '/workspace-settings',
      AttentionAction.reviewReversals => '/money/payments',
    };
