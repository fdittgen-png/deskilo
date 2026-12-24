// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The holds in place on the disposal page: each with what it keeps, who placed it, when and why. The list comes a page at
// a time; where the preview says that a hold keeps a record, the same facts open for that record. No purpose and no note.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_day.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_holds.dart';
import '../../providers/client_record_hold_providers.dart';
import 'client_record_disposal_words.dart';
import 'client_record_reads_list.dart' show clientRecordReadFailed;

/// Whose record [record] is, its kind, its day of creation, and that it is archived when it is.
class HeldRecordFacts extends ConsumerWidget {
  const HeldRecordFacts({super.key, required this.record, required this.timezone});

  final HeldRecord record;

  /// The business's time zone: the day of creation is the one of its clock.
  final String? timezone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final created = appFormatOf(context).dates(DateShape.date).format(businessDateOf(record.createdAt, timezone));
    final name = disposalClientName(l10n, record.memberId, record.memberName, filmed: ref.watch(recordingPrivacyProvider));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: Theme.of(context).textTheme.titleSmall),
        Text(disposalKindText(l10n, record.category, created)),
        if (record.state == ClientRecordState.archived) Text(l10n.clientRecordArchived),
      ],
    );
  }
}

/// One hold: what it keeps, who placed it, when and why, and with [onRelease] the button that releases it.
class HoldFacts extends StatelessWidget {
  const HoldFacts({super.key, required this.hold, required this.timezone, this.onRelease});

  final ClientRecordHold hold;
  final String? timezone;
  final VoidCallback? onRelease;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final day = appFormatOf(context).dates(DateShape.date).format(businessDateOf(hold.placedAt, timezone));
    final record = hold.record;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (record != null)
                  HeldRecordFacts(record: record, timezone: timezone)
                else
                  Text(
                    hold.scope == HoldScope.business ? l10n.recordHoldOnBusiness : l10n.recordHoldOnOther,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                Text(hold.placedByName.isEmpty
                    ? l10n.recordHoldPlacedByNobody(day)
                    : l10n.recordHoldPlacedBy(hold.placedByName, day)),
                Text(l10n.tillDaySessionReason(hold.reason)),
              ],
            ),
          ),
          if (onRelease case final release?)
            TextButton(
              key: ValueKey('record-hold-release-${hold.id}'),
              onPressed: release,
              child: Text(l10n.recordHoldRelease),
            ),
        ],
      ),
    );
  }
}

/// What can be done with the list of holds: read its next page, place one on the whole business, release one.
typedef HoldsActs = ({VoidCallback onMore, VoidCallback onPlace, ValueChanged<ClientRecordHold> onRelease});

/// The holds in [read], under their heading, each part built when it is scrolled to. On a server without
/// them it is the one sentence that says so; a list that failed says that, with [onRetry].
List<WidgetBuilder> holdsItems(
  AsyncValue<ClientRecordHoldsShown> read, {
  required Widget heading,
  required String? timezone,
  required VoidCallback onRetry,
  required HoldsActs acts,
}) {
  final error = read.error;
  if (error is HoldsNotOnServer) {
    return [
      (context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.lg),
        child: Text(context.l10n.recordHoldsOldServer, key: const ValueKey('record-holds-old-server')),
      ),
    ];
  }
  final shown = read.value;
  return [
    (_) => heading,
    if (error != null)
      (context) => KeyedSubtree(
        key: const ValueKey('record-holds-failed'),
        child: clientRecordReadFailed(context.l10n, error, onRetry: onRetry),
      ),
    if (shown == null && error == null) (_) => const LoadingView(),
    if (shown != null) ...[
      (context) => Text(context.l10n.recordHoldsIntro),
      if (shown.items.isEmpty)
        (context) => Text(context.l10n.recordHoldsNone, key: const ValueKey('record-holds-none')),
      for (final hold in shown.items)
        (_) => HoldFacts(
          key: ValueKey('record-hold-${hold.id}'),
          hold: hold,
          timezone: timezone,
          onRelease: () => acts.onRelease(hold),
        ),
      if (shown.moreError case final failed?)
        (context) => KeyedSubtree(
          key: const ValueKey('record-holds-more-failed'),
          child: clientRecordReadFailed(context.l10n, failed, onRetry: acts.onMore),
        )
      else if (shown.next != null)
        (context) => Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('record-holds-more'),
            onPressed: shown.readingMore ? null : acts.onMore,
            child: Text(context.l10n.recordHoldsMore),
          ),
        ),
      if (shown.ofBusiness == null)
        (context) => Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            key: const ValueKey('record-hold-place-business'),
            onPressed: acts.onPlace,
            child: Text(context.l10n.recordHoldPlaceBusiness),
          ),
        ),
    ],
  ];
}

/// Shows what keeps the record [recordId]: the hold on the business and the one on the record. Answers the hold the person
/// wants to release, or null.
Future<ClientRecordHold?> showWhyHeld(
  BuildContext context,
  String workspaceId,
  String recordId, {
  required String? timezone,
}) => showAppDialog<ClientRecordHold>(
  context: context,
  builder: (_) => _WhyHeld(workspaceId: workspaceId, recordId: recordId, timezone: timezone),
);

/// The dialog of [showWhyHeld]. The hold on a record can stand on a later page of the list: the pages are read until it is
/// found or the list ends.
class _WhyHeld extends ConsumerWidget {
  const _WhyHeld({required this.workspaceId, required this.recordId, required this.timezone});

  final String workspaceId;
  final String recordId;
  final String? timezone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = clientRecordHoldsProvider(workspaceId);
    final read = ref.watch(provider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final shown = read.value;
    final own = shown?.of(recordId);
    final error = read.error ?? shown?.moreError;
    final searching = error == null && (shown == null || (own == null && shown.next != null));
    if (searching && shown != null && !shown.readingMore) {
      // a provider is not written while a widget is built
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) unawaited(ref.read(provider.notifier).more());
      });
    }
    final holds = [?shown?.ofBusiness, ?own];
    return AlertDialog(
      key: const ValueKey('record-hold-why'),
      scrollable: true,
      title: Text(l10n.recordHoldWhyTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final hold in holds)
            HoldFacts(hold: hold, timezone: timezone, onRelease: () => Navigator.of(context).pop(hold)),
          if (searching) const LoadingView(),
          if (read.error case final failed?)
            clientRecordReadFailed(l10n, failed, onRetry: () => ref.invalidate(provider))
          else if (error != null)
            // the pages before are read: only the next one is asked again
            clientRecordReadFailed(l10n, error, onRetry: () => unawaited(ref.read(provider.notifier).more())),
          if (holds.isEmpty && !searching && error == null) Text(l10n.recordHoldWhyGone),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('record-hold-why-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}
