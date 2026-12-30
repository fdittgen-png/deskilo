// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 4 -- on a billing customer's record, when the customer is a business linked to this one: the classes this
// business's people taught there, if the customer shares them (the practitioner hours grant). A month at a time, each
// teacher with their classes (day, times, service) and the hours in all, to invoice the customer. A customer that
// shares nothing shows nothing; a read that failed says so, never "no class".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/business_day_provider.dart';
import 'billing_party_link_texts.dart';

class HeldClassesCard extends ConsumerStatefulWidget {
  const HeldClassesCard({super.key, required this.workspaceId, required this.hostWorkspaceId});

  final String workspaceId;

  /// The customer's own business, which shares the classes.
  final String hostWorkspaceId;

  @override
  ConsumerState<HeldClassesCard> createState() => _HeldClassesCardState();
}

class _HeldClassesCardState extends ConsumerState<HeldClassesCard> {
  /// The month shown, as its first day; the business's month at first.
  late DateTime _month = () {
    final businessDay = ref.read(businessDayProvider);
    return DateTime(businessDay.year, businessDay.month);
  }();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final key = (widget.workspaceId, widget.hostWorkspaceId, _month, DateTime(_month.year, _month.month + 1, 0));
    final hours = ref.watch(partyLinkHoursProvider(key));
    // a host that shares nothing shows nothing
    if (hours case AsyncData(value: null)) return const SizedBox.shrink();
    final materials = MaterialLocalizations.of(context);
    return Card(
      key: ValueKey('held-classes-${widget.hostWorkspaceId}'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(l10n.heldClassesTitle, style: Theme.of(context).textTheme.titleSmall)),
                IconButton(
                  key: const ValueKey('held-classes-previous'),
                  tooltip: materials.previousMonthTooltip,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                ),
                Text(format.dates(DateShape.monthYear).format(_month), key: const ValueKey('held-classes-month')),
                IconButton(
                  key: const ValueKey('held-classes-next'),
                  tooltip: materials.nextMonthTooltip,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                ),
              ],
            ),
            AsyncReadBody.part(
              value: hours,
              retryKey: const ValueKey('held-classes-retry'),
              onRetry: () => ref.invalidate(partyLinkHoursProvider(key)),
              refusal: (error) => billingPartyLinkReadRefusalText(l10n, error),
              data: (shared) => _MonthOfClasses(month: _month, teachers: shared ?? const []),
            ),
          ],
        ),
      ),
    );
  }
}

/// The classes of [month] by teacher with the hours in all, and why a teacher shows none.
class _MonthOfClasses extends ConsumerWidget {
  const _MonthOfClasses({required this.month, required this.teachers});

  /// The month shown, as its first day.
  final DateTime month;
  final List<TeacherHours> teachers;

  /// The teacher's name, an invented one while the app is being filmed.
  String _name(WidgetRef ref, TeacherHours t) =>
      ref.watch(recordingPrivacyProvider) ? recordingName(t.teacher, t.teacher) : t.teacher;

  /// From which day the classes of [t] are shared, when the month has days before it: those are not among the classes
  /// shown. Null when the whole month is shared.
  String? _since(BuildContext context, TeacherHours t) => switch (t.sharedFrom) {
    final since? when since.isAfter(month) =>
      context.l10n.partyLinkHoursSince(personalFormatOf(context).calendarDay(since)),
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final minutes = teachers.fold(0, (sum, t) => sum + t.minutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (minutes == 0) Text(l10n.heldClassesNone, key: const ValueKey('held-classes-none')),
        for (final t in teachers) ...t.classes.isEmpty ? _without(context, ref, t) : _with(context, ref, t),
        if (minutes > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.heldClassesTotal(minutes ~/ 60, minutes % 60),
            key: const ValueKey('held-classes-total'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ],
    );
  }

  /// A teacher with classes: the name, the first shared day where it matters, and each class.
  List<Widget> _with(BuildContext context, WidgetRef ref, TeacherHours t) {
    final format = personalFormatOf(context);
    return [
      const SizedBox(height: AppSpacing.sm),
      Text(_name(ref, t), style: Theme.of(context).textTheme.labelLarge),
      if (_since(context, t) case final since?) Text(since),
      for (final c in t.classes)
        Text(
          '${format.dates(DateShape.weekdayMonthDay).format(c.day)} · '
          '${format.time(c.startsAt)}–${format.time(c.endsAt)} · ${c.service}',
        ),
    ];
  }

  /// A teacher without a class: what is missing at the customer, or the day the classes are shared from.
  List<Widget> _without(BuildContext context, WidgetRef ref, TeacherHours t) {
    final missing = t.chosenDate
        ? context.l10n.heldClassesChosenDate(_name(ref, t))
        : t.engagementMissing ? context.l10n.heldClassesNoEngagement(_name(ref, t)) : null;
    final why = missing ?? _since(context, t);
    return [
      if (why != null)
        Padding(
          key: ValueKey('held-classes-why-${t.linkId}'),
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(missing != null ? why : '${_name(ref, t)} · $why'),
        ),
    ];
  }
}
