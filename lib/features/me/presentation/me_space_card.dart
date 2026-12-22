// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — one of my spaces on Me › Home: tap to enter it, the menu to
// leave it. Leaving is ordinary and reversible by rejoining; leaving AND
// erasing my data stays the stronger action under Privacy.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/space_entry.dart';
import '../../../core/demo/presentation/demo_environment.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/presentation/member_labels.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/space_pairs.dart';
import '../providers/me_providers.dart';
import '../providers/space_attention_provider.dart';
import '../providers/space_prefs_provider.dart';

class MeSpaceCard extends ConsumerWidget {
  const MeSpaceCard({
    super.key,
    required this.space,
    required this.member,
    this.lastUsed = false,
  });

  /// Production is twice as wide as development in the row it shares.
  static const int prodFlex = 2;
  static const int devFlex = 1;

  /// What a button spends besides its label: its padding, the dot with its
  /// gap, and the card's own end gap.
  static const double labelExtras =
      AppSpacing.md * 2 + 8 + AppSpacing.sm + AppSpacing.sm;

  /// The least height of a button.
  static const double buttonHeight = 52;

  /// The most lines the label takes, and the count in words.
  static const int textLines = 2;

  final Workspace space;
  final Member? member;
  final bool lastUsed;

  bool get _pending => member?.status == MemberStatus.pending;

  /// Active, or waiting for approval (the entry then shows the approval
  /// page). Paused, exited or no row: no access to this side.
  bool get _hasAccess =>
      member?.status == MemberStatus.active || _pending;

  String _tooltip(
    AppLocalizations l10n, {
    required String environment,
    required bool demo,
    required String? status,
    required int waiting,
  }) => [
    space.name,
    environment,
    if (demo)
      l10n.meDemoSessionBadgeHint
    else if (space.isDevelopment)
      l10n.meTestBusinessHint
    else
      l10n.uxRealSpaceHint,
    ?status,
    if (lastUsed) l10n.meSpaceLastUsed,
    if (waiting > 0) l10n.meSpaceNotifications(waiting),
  ].join(' · ');

  /// Whether the [count] in words stands whole next to [label], or under it,
  /// in a button [width] wide: no word broken, and within the button's own
  /// height, so a row with a count is as tall as one without.
  static bool countFits(
    BuildContext context, {
    required String label,
    required String count,
    required double width,
    required bool lastUsed,
  }) {
    final theme = Theme.of(context).textTheme;
    final room =
        width - AppSpacing.md * 2 - AppSpacing.sm - (lastUsed ? 16 + AppSpacing.xs : 8 + AppSpacing.sm);
    if (room <= 0) return false;
    TextPainter laidOut(String text, TextStyle? style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: textLines,
    )..layout(maxWidth: room);
    final said = laidOut(label, theme.labelLarge?.strong);
    final counted = laidOut(count, theme.labelSmall);
    final oneRow = said.width + AppSpacing.sm + counted.width <= room;
    final fits =
        !counted.didExceedMaxLines &&
        counted.minIntrinsicWidth <= room &&
        (oneRow || said.height + counted.height <= buttonHeight);
    said.dispose();
    counted.dispose();
    return fits;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) => _button(context, ref, constraints.maxWidth),
  );

  /// The button of this side, in the [width] its row gives it.
  Widget _button(BuildContext context, WidgetRef ref, double width) {
    final l10n = context.l10n;
    final role = member == null ? null : memberRoleLabel(l10n, member!);
    final demo = DemoEnvironment.maybeOf(context) != null;
    final isProd = space.env.isProduction;
    final environment = demo ? l10n.demoSessionBadge : isProd
        ? l10n.meRealBusiness
        : l10n.meTestBusiness;
    final status = _pending
        ? (l10n.meSpacePending)
        : role;
    final brightness = Theme.of(context).brightness;
    // #2313 — what waits for me on THIS side, so the app icon's count
    // can be traced to its space and environment.
    final waiting = _hasAccess
        ? ref.watch(spaceAttentionCountsProvider)[space.id] ?? 0
        : 0;
    // Green says the space is real, orange says it is one to try things in
    // (#917); the word is on the tile as well, and the colour is a tint, not
    // a block, so the list stays calm.
    final openLabel = openLabelOf(l10n, space);
    final named = waiting > 0 &&
        WindowClass.of(context).index >= WindowClass.expanded.index &&
        countFits(
          context,
          label: openLabel,
          count: l10n.meSpaceNotifications(waiting),
          width: width,
          lastUsed: lastUsed,
        );
    final tone = isProd
        ? AppEnvironmentColors.productionOf(brightness)
        : AppEnvironmentColors.developmentOf(brightness);
    return Padding(
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
        child: Builder(
          builder: (buttonContext) => Tooltip(
            message: _tooltip(l10n, environment: environment, demo: demo, status: status, waiting: waiting),
            // #4071 — the count is named where it is shown: in words beside the
            // label from the desk's width, and to a screen reader everywhere
            // (the badge's bare number is left out of the semantics tree).
            child: Badge(
              key: ValueKey('me-space-badge-${space.id}'),
              label: ExcludeSemantics(child: Text(waiting > 99 ? '99+' : '$waiting')),
              isLabelVisible: waiting > 0 && !named,
              backgroundColor: Theme.of(context).colorScheme.primary,
              textColor: Theme.of(context).colorScheme.onPrimary,
              child: FilledButton(
                key: ValueKey('me-space-${space.id}'),
                style: FilledButton.styleFrom(
                  padding: AppSpacing.mdH,
                  minimumSize: const Size(48, buttonHeight),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadius.lgAll,
                  ),
                  elevation: 0,
                  backgroundColor: tone.withValues(alpha: isProd ? .18 : .12),
                  foregroundColor: tone,
                  disabledBackgroundColor: tone.withValues(alpha: .06),
                  disabledForegroundColor: tone.withValues(alpha: .38),
                ),
                // 0379 — both sides hold the same people; a side whose
                // membership is not active for this person is shown
                // disabled and does nothing.
                onPressed: !_hasAccess ? null : () {
                  // The "recently used" sort remembers when I went in.
                  unawaited(ref
                      .read(spacePrefsProvider.notifier)
                      .touch(spaceRowKeyOf(space), ref.read(clockProvider).now()));
                  final box = buttonContext.findRenderObject() as RenderBox?;
                  final from = box == null
                      ? null
                      : box.localToGlobal(Offset.zero) & box.size;
                  unawaited(enterSpace(context, ref, space, from: from));
                },
                child: _SpaceButtonLabel(
                  spaceId: space.id,
                  openLabel: openLabel,
                  waiting: waiting,
                  named: named,
                  lastUsed: lastUsed,
                  tone: tone,
                ),
              ),
            ),
          ),
        ),
    );
  }

  /// What [space]'s button says: the business's own, or its test twin.
  static String openLabelOf(AppLocalizations l10n, Workspace space) =>
      space.env.isProduction ? l10n.uxOpenWorkspace : l10n.meTestBusiness;
}

/// What the button of one side says: its label, the dot or the "last used"
/// mark, and (from the desk's width, where it fits whole) the count in words
/// (#4071); where it does not fit, the badge shows the number. A screen reader gets the label and the named count as one phrase.
class _SpaceButtonLabel extends StatelessWidget {
  const _SpaceButtonLabel({
    required this.spaceId,
    required this.openLabel,
    required this.waiting,
    required this.named,
    required this.lastUsed,
    required this.tone,
  });

  final String spaceId;
  final String openLabel;
  final int waiting;
  final bool named;
  final bool lastUsed;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: [
        openLabel,
        if (waiting > 0) l10n.meSpaceNotifications(waiting),
      ].join(', '),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lastUsed) ...[
            Icon(
              Icons.history,
              size: 16,
              key: ValueKey('me-space-last-$spaceId'),
            ),
            const SizedBox(width: AppSpacing.xs),
          ] else ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            // Beside the label while one line holds both, else under it.
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  openLabel,
                  maxLines: MeSpaceCard.textLines,
                  textAlign: TextAlign.center,
                  style: text.labelLarge?.strong,
                ),
                if (named)
                  Text(
                    l10n.meSpaceNotifications(waiting),
                    key: ValueKey('me-space-count-$spaceId'),
                    maxLines: MeSpaceCard.textLines,
                    textAlign: TextAlign.center,
                    style: text.labelSmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks, then leaves [space]; owners must hand it over first.
Future<void> confirmLeaveSpace(
  BuildContext context,
  WidgetRef ref,
  Workspace space,
  Member? member,
) async {
  final l10n = context.l10n;
  // #3683 -- the container outlives this page: the lists are refreshed
  // whether or not the page is still there once the server has answered.
  final container = ProviderScope.containerOf(context);
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.meLeaveTitle(space.name)),
      content: Text(
        l10n.meLeaveBody,
      ),
      actions: [
        TextButton(
          key: const ValueKey('me-leave-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('me-leave-confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.meLeaveAction),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final ok = await runGuarded(
    context,
    domain: 'me',
    message: 'leave space failed',
    errorText:
        l10n.meLeaveFailed,
    action: () => ref
        .read(meActionsProvider)
        .leave(space.id, isOwner: member?.isOwner ?? false),
  );
  if (!ok) return;
  container
    ..invalidate(myWorkspacesProvider)
    ..invalidate(myMembershipsProvider)
    ..invalidate(personalWorkspaceRefsProvider);
  if (!context.mounted) return;
  AppSnack.success(
    context,
    l10n.meLeaveDone(space.name),
  );
}

/// The buttons of one business on Me's home (#4131): side by side while every
/// word of each label fits its button whole, else one under the other, the
/// business's own first, each as wide as the card. A word is never broken.
class MeSpaceActions extends StatelessWidget {
  const MeSpaceActions({super.key, required this.sides, this.lastUsedId});

  /// The business's sides, each with the person's membership of it.
  final List<(Workspace, Member?)> sides;
  final String? lastUsedId;

  static int _flexOf(Workspace space) =>
      space.env.isProduction ? MeSpaceCard.prodFlex : MeSpaceCard.devFlex;

  /// Whether the longest word of [label] fits one line of a button [width] wide.
  static bool wordFits(BuildContext context, String label, double width) {
    final style = (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
        .strong;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var longest = 0.0;
    for (final word in label.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      if (painter.width > longest) longest = painter.width;
      painter.dispose();
    }
    return longest <= width - MeSpaceCard.labelExtras;
  }

  Widget _card((Workspace, Member?) side) => MeSpaceCard(
    space: side.$1,
    member: side.$2,
    lastUsed: side.$1.id == lastUsedId,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // A space without a production side keeps development at the right.
    final lead = sides.any((s) => s.$1.env.isProduction)
        ? 0
        : MeSpaceCard.prodFlex;
    final total = sides.fold<int>(lead, (sum, s) => sum + _flexOf(s.$1));
    return LayoutBuilder(
      builder: (context, constraints) {
        final fits = sides.every(
          (s) => wordFits(
            context,
            MeSpaceCard.openLabelOf(l10n, s.$1),
            constraints.maxWidth * _flexOf(s.$1) / total,
          ),
        );
        if (fits) {
          return Row(
            children: [
              if (lead > 0) const Spacer(flex: MeSpaceCard.prodFlex),
              for (final side in sides)
                Expanded(flex: _flexOf(side.$1), child: _card(side)),
            ],
          );
        }
        final ordered = [...sides]
          ..sort(
            (a, b) =>
                (b.$1.env.isProduction ? 1 : 0) -
                (a.$1.env.isProduction ? 1 : 0),
          );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, side) in ordered.indexed) ...[
              if (i > 0) const SizedBox(height: AppSpacing.sm),
              _card(side),
            ],
          ],
        );
      },
    );
  }
}
