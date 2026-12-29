// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page on which the owner lets a business move to another server: what the owner does, how far the move is, and the code for
// the new server once this one has let go. That code stands on this page alone.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/country_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/labeled_rows.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/business_move.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../providers/business_move_providers.dart';
import 'widgets/business_connections_list.dart';
import 'widgets/business_move_form.dart';
import 'widgets/business_move_people.dart';
import 'widgets/business_partners_list.dart';
import 'widgets/second_factor_sheet.dart';

/// The move of the selected business, for its owner alone.
class BusinessMoveScreen extends ConsumerWidget {
  const BusinessMoveScreen({super.key});

  /// Asks for the second factor and reads the move with it.
  Future<void> _show(BuildContext context, WidgetRef ref, VoidCallback readAgain) async {
    if (await SecondFactorSheet.ask(context, ref) && context.mounted) readAgain();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    final member = ref.watch(myMemberProvider);
    return Scaffold(
      appBar: pageBar(context, title: l10n.businessMoveTitle),
      body: workspace == null
          ? const LoadingView()
          : AsyncReadBody(
              value: member,
              onRetry: () => ref.invalidate(myMemberProvider),
              data: (me) => SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: me?.isOwner ?? false
                      ? _ofOwner(context, ref, workspace.id)
                      : [Text(l10n.refusalMoveNotOwner, key: const ValueKey('business-move-not-owner'))],
                ),
              ),
            ),
    );
  }

  /// What the owner reads: what to do, then how far the move is.
  List<Widget> _ofOwner(BuildContext context, WidgetRef ref, String workspaceId) {
    final l10n = context.l10n;
    void readAgain() => ref.read(readMoveAgainProvider)(workspaceId);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(l10n.businessMoveIntro)),
          HelpDot(l10n.businessMoveTitle, anchor: HelpAnchor.workspaceMove),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(l10n.businessMoveMembers),
      const SizedBox(height: AppSpacing.lg),
      AsyncReadBody<BusinessMoveSeen>.part(
        value: ref.watch(businessMoveProvider(workspaceId)),
        onRetry: readAgain,
        retryKey: const ValueKey('business-move-retry'),
        refusal: (error) => knownRefusalText(l10n, error),
        data: (seen) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: switch (seen) {
            BusinessMoveSeen(locked: true) => [
              Text(l10n.businessMoveLocked, key: const ValueKey('business-move-locked')),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton(
                key: const ValueKey('business-move-show'),
                onPressed: () => _show(context, ref, readAgain),
                child: Text(l10n.businessMoveShow),
              ),
            ],
            BusinessMoveSeen(:final move?) => [_MoveNow(workspaceId: workspaceId, move: move), BusinessConnectionsList(workspaceId), BusinessPartnersList(workspaceId), BusinessMovePeople(workspaceId)],
            _ => [Text(l10n.businessMoveUnknownHere, key: const ValueKey('business-move-unknown'))],
          },
        ),
      ),
    ];
  }
}

/// How far the [move] is, and what the owner can do now.
class _MoveNow extends StatelessWidget {
  const _MoveNow({required this.workspaceId, required this.move});

  final String workspaceId;
  final BusinessMove move;

  /// Opens the form for the line of a new server.
  Future<void> _enter(BuildContext context) => showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => BusinessMoveForm(workspaceId: workspaceId),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final agreedAt = move.agreedAt;
    if (move.releasedAt case final releasedAt?) {
      return Column(
        key: const ValueKey('business-move-released'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(l10n.businessMoveReleased),
          Text(l10n.businessMoveReleasedTo(move.name, move.address, format.date(releasedAt))),
          if (move.release case final release?) ...[const SizedBox(height: AppSpacing.lg), _Release(release)],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (agreedAt == null)
          Text(l10n.businessMoveNothing, key: const ValueKey('business-move-nothing'))
        else ...[
          Text(
            l10n.businessMoveAgreed(move.name, move.address, format.date(agreedAt)),
            key: const ValueKey('business-move-agreed'),
          ),
          Text(l10n.businessMoveStandsIn(localizedCountryName(l10n, move.country))),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.businessMoveAgreedNext),
        ],
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey('business-move-enter'),
          onPressed: () => _enter(context),
          child: Text(agreedAt == null ? l10n.businessMoveEnter : l10n.businessMoveOther),
        ),
      ],
    );
  }
}

/// The code that opens the copy on the new server, to be read or copied. Its button is named without the code: the label of the
/// shared copy button repeats its value, which a screen recorder could keep.
class _Release extends StatelessWidget {
  const _Release(this.release);

  final String release;

  /// Puts the code on the clipboard and says so.
  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: release));
    if (context.mounted) AppSnack.success(context, context.l10n.kitCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(release, key: const ValueKey('business-move-release')),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.businessMoveReleaseUse),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          key: const ValueKey('business-move-release-copy'),
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_outlined),
          label: Text(l10n.businessMoveReleaseCopy),
        ),
      ],
    );
  }
}
