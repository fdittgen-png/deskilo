// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The businesses at rest, on the operator's Diagnostics page below the other servers: what rests since when and why, the way to
// wake one, and the way to the form that puts one to rest. The server tells the list only after the second factor.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/business_rest.dart';
import '../../providers/businesses_at_rest_providers.dart';
import 'rest_business_form.dart';
import 'second_factor_sheet.dart';

/// What a business rests for, in words.
String restReasonText(AppLocalizations l10n, RestReason reason) => switch (reason) {
  RestReason.movingAway => l10n.businessRestMoving,
  RestReason.arrived => l10n.businessRestArrived,
  RestReason.movedAway => l10n.businessRestMoved,
  RestReason.shown => l10n.businessRestShown,
  RestReason.other => l10n.businessRestOther,
};

/// The list of what rests. Nothing on a server that does not know it.
class BusinessesAtRestSection extends ConsumerWidget {
  const BusinessesAtRestSection({super.key});

  /// Asks for the second factor and reads the list with it.
  Future<void> _show(BuildContext context, WidgetRef ref) async {
    if (await SecondFactorSheet.ask(context, ref) && context.mounted) ref.read(readRestingAgainProvider)();
  }

  /// Asks for the second factor when this session has none, then opens the form.
  Future<void> _put(BuildContext context, WidgetRef ref, BusinessesAtRest now) async {
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => RestBusinessForm(resting: {for (final b in now.businesses) b.id}),
    );
  }

  /// Asks for the second factor, takes a pass for the command line and shows it once.
  Future<void> _pass(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    String? pass;
    final problem = await guardSave(
      domain: 'instance',
      message: 'no pass for the command line',
      action: () async => pass = await ref.read(movePassProvider)(),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.businessRestNotDone,
    );
    if (!context.mounted) return;
    if (problem != null) return AppSnack.error(context, problem);
    if (pass case final pass?) await showMovePass(context, pass);
  }

  /// Says what waking [business] means, and does it.
  Future<void> _wake(BuildContext context, WidgetRef ref, BusinessAtRest business) async {
    final l10n = context.l10n;
    if (!await showWakeBusiness(context, business.name) || !context.mounted) return;
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    final problem = await guardSave(
      domain: 'instance',
      message: 'business not woken',
      action: () => ref.read(wakeBusinessProvider)(business.id),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.businessRestNotDone,
    );
    if (problem != null && context.mounted) AppSnack.error(context, problem);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<BusinessesAtRest?>.part(
      value: ref.watch(businessesAtRestProvider),
      onRetry: () => ref.invalidate(businessesAtRestProvider),
      data: (now) => now == null
          ? const SizedBox.shrink()
          : Column(
              key: const ValueKey('businesses-at-rest'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.lg),
                SectionHeading(l10n.businessRestTitle),
                if (now.locked)
                  Text(l10n.businessRestLocked, key: const ValueKey('businesses-at-rest-locked'))
                else if (now.businesses.isEmpty)
                  Text(l10n.businessRestEmpty, key: const ValueKey('businesses-at-rest-empty')),
                for (final business in now.businesses)
                  _Entry(business: business, onWake: () => _wake(context, ref, business)),
                const SizedBox(height: AppSpacing.sm),
                if (now.locked)
                  OutlinedButton(
                    key: const ValueKey('businesses-at-rest-show'),
                    onPressed: () => _show(context, ref),
                    child: Text(l10n.businessRestShow),
                  )
                else
                  OutlinedButton(
                    key: const ValueKey('business-rest-put'),
                    onPressed: () => _put(context, ref, now),
                    child: Text(l10n.businessRestPut),
                  ),
                if (!now.locked)
                  TextButton(
                    key: const ValueKey('business-move-pass'),
                    onPressed: () => _pass(context, ref),
                    child: Text(l10n.businessMovePassAction),
                  ),
              ],
            ),
    );
  }
}

/// One business that rests: its name, since when and why, the note, how many rights were used, and the way to wake it.
class _Entry extends StatelessWidget {
  const _Entry({required this.business, required this.onWake});

  final BusinessAtRest business;
  final VoidCallback onWake;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final arrived = business.reason == RestReason.arrived;
    return Padding(
      key: ValueKey('business-at-rest-${business.id}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(business.name, style: Theme.of(context).textTheme.titleMedium),
          Text(l10n.businessRestSince(format.date(business.since))),
          Text(restReasonText(l10n, business.reason)),
          if (business.note.isNotEmpty) Text(business.note),
          if (business.rightLastAt case final last? when business.rightsUsed > 0)
            Text(l10n.businessRestRights(business.rightsUsed, format.date(last))),
          if (arrived)
            Text(l10n.businessRestArrivedWhy, key: ValueKey('business-arrived-${business.id}'))
          else if (business.reason == RestReason.movedAway)
            Text(l10n.businessRestMovedWhy, key: ValueKey('business-moved-${business.id}'))
          else ...[
            if (business.reason == RestReason.shown)
              Text(l10n.businessRestShownWhy, key: ValueKey('business-shown-${business.id}')),
            TextButton(
              key: ValueKey('business-wake-${business.id}'),
              onPressed: onWake,
              child: Text(l10n.businessRestWake),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows the [pass] for the command line, to be copied by hand.
@visibleForTesting
Future<void> showMovePass(BuildContext context, String pass) => showAppDialog<void>(
  context: context,
  builder: (shown) => AlertDialog(
    key: const ValueKey('business-move-pass-shown'),
    scrollable: true,
    title: Text(shown.l10n.businessMovePassAction),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(pass, key: const ValueKey('business-move-pass-text')),
        const SizedBox(height: AppSpacing.sm),
        Text(shown.l10n.businessMovePassText),
      ],
    ),
    actions: [
      TextButton(
        key: const ValueKey('business-move-pass-close'),
        onPressed: () => Navigator.of(shown).pop(),
        child: Text(shown.l10n.commonClose),
      ),
    ],
  ),
);

/// Says what waking the business called [name] means; true when the person wants it.
@visibleForTesting
Future<bool> showWakeBusiness(BuildContext context, String name) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (ask) => AlertDialog(
      key: const ValueKey('business-wake-ask'),
      title: Text(l10n.businessRestWake),
      content: Text(l10n.businessRestWakeAsk(name)),
      actions: [
        TextButton(
          key: const ValueKey('business-wake-cancel'),
          onPressed: () => Navigator.of(ask).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('business-wake-confirm'),
          onPressed: () => Navigator.of(ask).pop(true),
          child: Text(l10n.businessRestWake),
        ),
      ],
    ),
  );
  return sure ?? false;
}
