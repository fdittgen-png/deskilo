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
    final filming = ref.watch(recordingPrivacyProvider);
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
              data: (shared) {
                final teachers = shared ?? const <TeacherHours>[];
                final minutes = teachers.fold(0, (sum, t) => sum + t.minutes);
                if (minutes == 0) return Text(l10n.heldClassesNone, key: const ValueKey('held-classes-none'));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final t in teachers)
                      if (t.classes.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          filming ? recordingName(t.teacher, t.teacher) : t.teacher,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        for (final c in t.classes)
                          Text(
                            '${format.dates(DateShape.weekdayMonthDay).format(c.day)} · '
                            '${format.time(c.startsAt)}–${format.time(c.endsAt)} · ${c.service}',
                          ),
                      ],
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      l10n.heldClassesTotal(minutes ~/ 60, minutes % 60),
                      key: const ValueKey('held-classes-total'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
