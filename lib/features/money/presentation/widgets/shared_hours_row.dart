// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a teacher's confirmed link: the switch that shares the classes held with the teacher's own business, the first day
// they are shared from, and what is still missing before that business reads any.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/date_field.dart';
import '../../../../core/ui/form_commit_controls.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/business_day_provider.dart';
import '../screens/money_view_data.dart';
import 'billing_party_link_texts.dart';

/// The switch, saved the moment it changes, and the first day, saved by its button; a refusal is said under them.
class SharedHoursRow extends ConsumerStatefulWidget {
  const SharedHoursRow({
    super.key,
    required this.workspaceId,
    required this.link,
    required this.enabled,
    required this.onEngagements,
  });

  final String workspaceId;

  /// The teacher's confirmed link.
  final PartyLink link;

  /// False while the task around it is busy with the same link.
  final bool enabled;

  /// Leads to the engagements of the teacher.
  final VoidCallback onEngagements;

  @override
  ConsumerState<SharedHoursRow> createState() => _SharedHoursRowState();
}

class _SharedHoursRowState extends ConsumerState<SharedHoursRow> {
  bool _saving = false;
  String? _problem;

  /// The first day as it was typed or picked last; null while it is the one saved.
  DateTime? _typed;

  /// Shares the hours [from] a day on, or withdraws them: null when saved, else why not.
  Future<String?> _save({required bool share, DateTime? from}) async {
    final l10n = context.l10n;
    final outcome = await ref.read(partyLinkCommandProvider).shareHours(widget.link.id, share: share, from: from);
    // left meanwhile, nobody reads the answer here any more
    if (!mounted) return null;
    ref.invalidate(partyLinksProvider((widget.workspaceId, PartyLinkKind.teacher)));
    // the only thing a share can hold that the server does not take is a day that has not come at the host
    if (outcome case CommandRefused(:final refusal)
        when billingPartyLinkRefusalKindOf(refusal) == BillingPartyLinkRefusalKind.conflict) {
      return l10n.partyLinkHoursDayAhead;
    }
    return billingPartyLinkProblemText<void>(l10n, outcome);
  }

  /// Saves [from] as the first day; a refusal is said and leaves what was typed.
  Future<void> _saveDay(DateTime from) async {
    setState(() => _saving = true);
    final problem = await _save(share: true, from: from);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _problem = problem;
      if (problem == null) _typed = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final link = widget.link;
    final free = widget.enabled && !_saving;
    final since = link.hoursShared ? link.hoursSharedFrom : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCommitSwitchRow(
          key: const ValueKey('party-link-share-hours'),
          title: l10n.partyLinkShareHours(link.business),
          subtitle: since == null ? null : l10n.partyLinkHoursSince(personalFormatOf(context).calendarDay(since)),
          value: link.hoursShared,
          onCommit: free ? (share) => _save(share: share) : null,
        ),
        if (since != null) ...[
          AppDateField(
            key: const ValueKey('party-link-hours-day'),
            label: l10n.partyLinkHoursDay,
            value: since,
            last: ref.watch(businessDayProvider),
            enabled: free,
            onChanged: (read) => setState(() => _typed = read.date),
          ),
          if (_typed case final day? when day != since)
            TextButton(
              key: const ValueKey('party-link-hours-day-save'),
              onPressed: free ? () => _saveDay(day) : null,
              child: Text(l10n.commonSave),
            ),
        ],
        if (_problem case final problem?)
          Text(
            problem,
            key: const ValueKey('party-link-hours-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (link.hoursMissing != null) SharedHoursMissing(link: link, onEngagements: widget.onEngagements),
      ],
    );
  }
}

/// Why the business of [link] reads no hour although they are shared, and the way to what is missing.
class SharedHoursMissing extends ConsumerWidget {
  const SharedHoursMissing({super.key, required this.link, this.onEngagements});

  final PartyLink link;

  /// Leads to the engagements of the teacher; null where they stand on the same page.
  final VoidCallback? onEngagements;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final missing = link.hoursMissing;
    if (missing == null) return const SizedBox.shrink();
    final (text, way, go) = switch (missing) {
      HoursMissing.engagement => (
        l10n.partyLinkHoursNoEngagement(link.business),
        l10n.partyLinkHoursToEngagements,
        onEngagements,
      ),
      HoursMissing.supplierLink => (
        l10n.partyLinkHoursNoSupplierLink(link.business),
        l10n.partyLinkHoursToSuppliers,
        // the suppliers are open to whoever manages the purchases
        MoneyViewData.mayManagePurchases(ref) ? () => context.push(Routes.moneySuppliers) : null,
      ),
      // nothing is missing that a person could add
      HoursMissing.chosenDate => (l10n.partyLinkHoursChosenDate(link.business), '', null),
    };
    return Padding(
      key: ValueKey('party-link-hours-missing-${link.id}'),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text),
          if (go != null) TextButton(key: const ValueKey('party-link-hours-way'), onPressed: go, child: Text(way)),
        ],
      ),
    );
  }
}
