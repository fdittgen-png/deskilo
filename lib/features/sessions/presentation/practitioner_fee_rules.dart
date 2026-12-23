// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a freelance teacher earns, beside the engagement it is under: the fees in force and to come, each changed, taken back
// or ended here. Drawn only for whoever sets fees.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../money/providers/business_day_provider.dart'
    show businessDayProvider;
import '../domain/practitioner_engagements.dart';
import '../providers/session_fee_providers.dart';
import 'session_fee_rule_sheet.dart';
import 'session_fee_words.dart';

/// The fees of [engagement]; nothing for one that earns none, or for a person who does not set fees.
class PractitionerFeeRules extends ConsumerWidget {
  const PractitionerFeeRules({
    super.key,
    required this.workspaceId,
    required this.engagement,
    required this.services,
  });

  final String workspaceId;
  final PractitionerEngagement engagement;

  /// The services the engagement covers, as (id, name).
  final List<(String, String)> services;

  /// Opens the sheet of [rule], or of a new one.
  Future<bool> _open(
    BuildContext context,
    DateTime today,
    SessionFeeRule? rule,
  ) {
    final starts = engagement.validFrom;
    final month = DateTime(today.year, today.month);
    return showSessionFeeRuleSheet(
      context,
      FeeRuleTarget(
        workspaceId: workspaceId,
        engagementId: engagement.id,
        practitionerId: engagement.practitionerId,
        currency: appFormatOf(context).currencyCode,
        // the month is billed as a whole: a fee set today is meant for what the month already holds
        from: starts != null && starts.isAfter(month) ? starts : month,
        services: services,
      ),
      rule: rule,
    );
  }

  /// Takes back [rule], which paid nothing yet.
  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    SessionFeeRule rule,
  ) async {
    final l10n = context.l10n;
    final outcome = await ref
        .read(sessionFeeCommandsProvider)
        .removeRule(workspaceId, rule.id);
    if (!context.mounted) return;
    refreshFees(ref.invalidate, workspaceId);
    if (feeOutcomeText(l10n, outcome) case final text?) {
      AppSnack.error(context, text);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!engagement.kind.namesSupplier || !ref.watch(feesShownProvider)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final key = (
      workspaceId: workspaceId,
      practitionerId: engagement.practitionerId,
    );
    final today = ref.watch(businessDayProvider);
    return Column(
      key: ValueKey('practitioner-fees-${engagement.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.sessionFeeRulesTitle,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            HelpDot(l10n.sessionFeeRulesTitle, anchor: HelpAnchor.sessionFees),
          ],
        ),
        AsyncReadBody<List<SessionFeeRule>>.part(
          value: ref.watch(sessionFeeRulesProvider(key)),
          onRetry: () => ref.invalidate(sessionFeeRulesProvider(key)),
          data: (all) {
            final rules = [
              for (final r in all)
                if (r.engagementId == engagement.id && !r.endedBy(today)) r,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rules.isEmpty)
                  Text(
                    l10n.sessionFeeRulesNone,
                    key: ValueKey('fee-rules-none-${engagement.id}'),
                  ),
                for (final r in rules)
                  _RuleLine(
                    key: ValueKey('fee-rule-${r.id}'),
                    rule: r,
                    onOpen: () => _open(context, today, r),
                    onRemove: r.usedUntil != null
                        ? null
                        : () => _remove(context, ref, r),
                  ),
              ],
            );
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: ValueKey('fee-rule-add-${engagement.id}'),
            icon: const Icon(Icons.add),
            label: Text(l10n.sessionFeeSet),
            onPressed: () => _open(context, today, null),
          ),
        ),
      ],
    );
  }
}

/// One fee: its rate, the service and the days it is for, and what may be done with it.
class _RuleLine extends StatelessWidget {
  const _RuleLine({
    super.key,
    required this.rule,
    required this.onOpen,
    required this.onRemove,
  });

  final SessionFeeRule rule;
  final VoidCallback onOpen;

  /// Null once a confirmed statement paid with it.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final until = rule.validUntil;
    final from = format.calendarDay(rule.validFrom);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        feeRateWords(l10n, format, rule.amountMinor, rule.currency, rule.basis),
      ),
      subtitle: Text(
        [
          rule.serviceName ?? l10n.sessionFeeEveryService,
          if (until == null)
            l10n.sessionFeeFrom(from)
          else
            l10n.sessionFeeFromTo(
              from,
              format.calendarDay(
                DateTime(until.year, until.month, until.day - 1),
              ),
            ),
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('fee-rule-open-${rule.id}'),
            tooltip: rule.usedUntil == null
                ? l10n.sessionFeeChange
                : l10n.sessionFeeEnd,
            icon: Icon(
              rule.usedUntil == null
                  ? Icons.edit_outlined
                  : Icons.event_busy_outlined,
            ),
            // a basis this app does not know is not written back
            onPressed: rule.basis == null ? null : onOpen,
          ),
          if (onRemove != null)
            IconButton(
              key: ValueKey('fee-rule-remove-${rule.id}'),
              tooltip: l10n.sessionFeeTakeBack,
              icon: const Icon(Icons.close),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
