// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- when the business is closed: its closure days and public holidays, on their own page. They are facts
// of the business, not of its place bookings: a business that only gives sessions (whose timetable makes no session on a
// closed day) reaches them as well as one that books places. The rules for booking places stay on /availability.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../domain/closure_day.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';
import 'availability_actions.dart';
import 'availability_sections.dart';

class OpeningDaysScreen extends ConsumerWidget {
  const OpeningDaysScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final holidaysOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.publicHolidays);
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.availabilityClosureDays,
        actions: [HelpDot(l10n.helpTopicWorkingHours, anchor: AvailabilityHelpAnchor.availabilityClosureDays)],
      ),
      body: SingleChildScrollView(
        child: AsyncReadBody<List<ClosureDay>>.part(
          value: ref.watch(closureDaysProvider),
          onRetry: () => ref.invalidate(closureDaysProvider),
          data: (closures) => AvailabilityClosures(
            key: const ValueKey('opening-days-closures'),
            actions: AvailabilityActions(context, ref),
            closures: closures,
            holidaysOn: holidaysOn,
          ),
        ),
      ),
    );
  }
}
