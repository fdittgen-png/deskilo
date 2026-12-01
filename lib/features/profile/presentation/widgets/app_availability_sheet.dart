// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the platform owner's App availability: the channels this
// installation promises its apps on, the support window, and per
// compatibility number its receipts and the first day the oldest app
// accepted may be raised to it (migration 1051). A receipt is never edited:
// Correct records a new one that names it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/instance/app_availability.dart';
import '../../../../core/instance/app_availability_providers.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import 'app_receipt_form.dart';

/// Opens App availability as a full-height sheet: a platform tool reached
/// from the profile list, with no route of its own.
Future<void> showAppAvailabilitySheet(BuildContext context) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AppAvailabilityScreen(),
    );

@visibleForTesting
class AppAvailabilityScreen extends ConsumerWidget {
  const AppAvailabilityScreen({super.key});

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref,
    AppAvailability availability, {
    AppAvailabilityReceipt? correcting,
  }) => showAppReceiptForm(
    context,
    commands: ref.read(appAvailabilityCommandsProvider),
    today: availability.today,
    correcting: correcting,
    onSaved: () => ref.invalidate(appAvailabilityProvider),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final value = ref.watch(appAvailabilityProvider);
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.appAvailabilityTitle,
        actions: [
          HelpDot(
            l10n.appAvailabilityTitle,
            anchor: HelpAnchor.advancedAppAvailability,
          ),
        ],
      ),
      floatingActionButton: value.hasValue
          ? FloatingActionButton.extended(
              key: const ValueKey('app-availability-add'),
              icon: const Icon(Icons.add),
              label: Text(l10n.appAvailabilityAdd),
              onPressed: () => _openForm(context, ref, value.requireValue),
            )
          : null,
      body: AsyncReadBody<AppAvailability>(
        value: value,
        onRetry: () => ref.invalidate(appAvailabilityProvider),
        data: (availability) => _AvailabilityList(
          availability: availability,
          onCorrect: (receipt) =>
              _openForm(context, ref, availability, correcting: receipt),
        ),
      ),
    );
  }
}

class _AvailabilityList extends StatelessWidget {
  const _AvailabilityList({
    required this.availability,
    required this.onCorrect,
  });

  final AppAvailability availability;
  final ValueChanged<AppAvailabilityReceipt> onCorrect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final a = availability;
    final window = a.windowDays;
    return ListView(
      key: const ValueKey('app-availability-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        // the last receipt ends above the floating button
        kFabSafeBottom,
      ),
      children: [
        Text(
          a.promised.isEmpty
              ? l10n.appAvailabilityNothingPromised
              : l10n.appAvailabilityPromised(appChannelNames(l10n, a.promised)),
          key: const ValueKey('app-availability-promised'),
        ),
        if (window != null)
          Text(
            l10n.appAvailabilityWindow(window),
            key: const ValueKey('app-availability-window'),
          ),
        if (a.numbers.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: Text(l10n.appAvailabilityEmpty),
          ),
        for (final number in a.numbers)
          _NumberSection(availability: a, number: number, onCorrect: onCorrect),
      ],
    );
  }
}

class _NumberSection extends StatelessWidget {
  const _NumberSection({
    required this.availability,
    required this.number,
    required this.onCorrect,
  });

  final AppAvailability availability;
  final int number;
  final ValueChanged<AppAvailabilityReceipt> onCorrect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final earliest = availability.earliestFor(number);
    final missing = availability.missingFor(number);
    return Padding(
      key: ValueKey('app-availability-number-$number'),
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.appAvailabilityNumber(number),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (earliest != null)
            Text(
              l10n.appAvailabilityEarliest(format.calendarDay(earliest)),
              key: ValueKey('app-availability-earliest-$number'),
            )
          else if (missing.isNotEmpty)
            Text(
              l10n.appAvailabilityNotYetDue(appChannelNames(l10n, missing)),
              key: ValueKey('app-availability-due-$number'),
            ),
          for (final receipt in availability.receiptsOf(number))
            ListTile(
              key: ValueKey('app-availability-receipt-${receipt.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(appChannelName(l10n, receipt.channelWire)),
              subtitle: Text(
                [
                  l10n.appAvailabilitySince(format.calendarDay(receipt.since)),
                  receipt.evidence,
                  if (receipt.correctsId != null) l10n.appAvailabilityCorrects,
                ].join('\n'),
              ),
              // a channel this app does not know cannot be named in the form
              trailing: receipt.channel == null
                  ? null
                  : TextButton(
                      key: ValueKey('app-availability-correct-${receipt.id}'),
                      onPressed: () => onCorrect(receipt),
                      child: Text(l10n.appAvailabilityCorrect),
                    ),
            ),
        ],
      ),
    );
  }
}
