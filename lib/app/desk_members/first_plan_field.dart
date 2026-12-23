// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan somebody the desk adds begins with: none, unless one is chosen.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show VatRate, VatRegime, vatRegimeFromWire;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/dropdown_field.dart';
import '../../features/events/domain/request_proposal_from_json.dart';
import '../../features/events/domain/workspace_event.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/money/domain/fee_band.dart';
import '../../features/money/presentation/vat_price_label.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';

/// The choice "Plan": no plan first, then the levels the business offers, each
/// with what it costs a month.
class FirstPlanField extends ConsumerWidget {
  const FirstPlanField({super.key, required this.share, required this.onChanged});

  /// The chosen share in percent; 0 is no plan.
  final int share;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final workspace = switch (ref.watch(currentWorkspaceProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    // While the levels are read, or cannot be, no plan is the only choice.
    final levels = switch (ref.watch(subscriptionLevelsProvider)) {
      AsyncData(:final value) => value.offeredLevels,
      _ => const <int>[],
    };
    final bands = switch (ref.watch(feeBandsProvider)) {
      AsyncData(:final value) => value,
      _ => const <FeeBand>[],
    };
    final rates = switch (ref.watch(vatRatesProvider)) {
      AsyncData(:final value) => value,
      _ => const <VatRate>[],
    };
    final vat = vatRateSuffix(
      chargesVat:
          vatRegimeFromWire(workspace?.vatRegime) == VatRegime.vatRegistered,
      rates: rates,
      vatRateId: '',
      format: format,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AppDropdownField<int>(
        key: const ValueKey('managed-plan'),
        label: l10n.plansColPlan,
        helper: l10n.firstPlanHelper,
        value: share,
        items: [
          (0, l10n.planNone),
          for (final level in levels)
            if (level > 0)
              (
                level,
                _level(
                  l10n,
                  format,
                  level,
                  currency: workspace?.currencyCode,
                  bands: bands,
                  withVat: vat != null,
                ),
              ),
        ],
        itemKey: (level) => ValueKey('managed-plan-$level'),
        onChanged: (level) => onChanged(level ?? 0),
      ),
    );
  }

  /// [level] with its monthly price; the share alone while no fee is known.
  String _level(
    AppLocalizations l10n,
    AppFormat format,
    int level, {
    required String? currency,
    required List<FeeBand> bands,
    required bool withVat,
  }) {
    final share = format.ratePercent(level);
    final band = feeBandFor(bands, level);
    if (band == null || currency == null) return share;
    final amount = format.moneyIn(currency).formatMinor(band.feeCents);
    return withVat
        ? l10n.planLevelMonthVat(share, amount)
        : l10n.planLevelMonth(share, amount);
  }
}

/// The share asked for [memberId] while a decision on it waits, in percent;
/// null when none waits. It is read from the business's requests, as they are
/// now. When these cannot be read it is null too: the person is created, and
/// their page says which plan they have.
Future<int?> waitingFirstPlan(
  WidgetRef ref,
  String workspaceId,
  String memberId,
) async {
  final requests = ref.read(eventRepositoryProvider);
  ref.invalidate(eventsProvider);
  try {
    for (final e in await requests.fetchEvents(workspaceId)) {
      if (e.type == EventType.subscriptionChange &&
          e.subjectMemberId == memberId &&
          e.isPending) {
        return RequestProposal.of(e)?.figures.first.after.toInt();
      }
    }
  } on Object catch (error, stackTrace) {
    TraceLogger.instance.warn(
      'workspace',
      'whether the first plan waits could not be read',
      error: error,
      stackTrace: stackTrace,
    );
  }
  return null;
}
