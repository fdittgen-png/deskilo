// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who of a business has come to this server after its move, for the owner: with the code of the old server, without it, or not yet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/business_move_people.dart';
import '../../providers/business_people_providers.dart';

/// The list of the owner; nothing at all for a business that did not come from another server.
class BusinessMovePeople extends ConsumerWidget {
  const BusinessMovePeople(this.workspaceId, {super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<MovedPerson>?>.part(
    value: ref.watch(businessMovePeopleProvider(workspaceId)),
    onRetry: () => ref.read(readMovePeopleAgainProvider)(workspaceId),
    retryKey: const ValueKey('move-people-retry'),
    refusal: (error) => knownRefusalText(context.l10n, error),
    data: (people) => people == null ? const SizedBox.shrink() : _People(people),
  );
}

/// The count, the search and the [people].
class _People extends StatefulWidget {
  const _People(this.people);

  final List<MovedPerson> people;

  @override
  State<_People> createState() => _PeopleState();
}

class _PeopleState extends State<_People> {
  String _sought = '';

  /// How [person] came, in words.
  String _how(AppLocalizations l10n, MovedPerson person) {
    final day = switch (person.cameAt) {
      final at? => appFormatOf(context).date(at),
      null => '',
    };
    return switch (person.arrival) {
      MoveArrival.waiting => person.paused ? l10n.movePeoplePaused : l10n.movePeopleWaiting,
      MoveArrival.code => l10n.movePeopleCode(day),
      MoveArrival.you => l10n.seatDayMine,
      MoveArrival.withoutCode => switch (person.room) {
        MoveRoom.live => l10n.movePeopleWithoutLive(day),
        MoveRoom.test => l10n.movePeopleWithoutTest(day),
        MoveRoom.both => l10n.movePeopleWithoutBoth(day),
        null => l10n.movePeopleWithout(day),
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // the owner came with the business: they are on the list, and in no count
    final others = widget.people.where((p) => p.arrival != MoveArrival.you);
    final withCode = others.where((p) => p.arrival == MoveArrival.code).length;
    final without = others.where((p) => p.arrival == MoveArrival.withoutCode).length;
    final sought = foldForSearch(_sought.trim());
    final shown = [
      for (final p in widget.people)
        if (foldForSearch(p.name).contains(sought)) p,
    ];
    return Column(
      key: const ValueKey('move-people'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.lg),
        SectionHeading(l10n.movePeopleTitle),
        Text(l10n.movePeopleCount(withCode, others.length), key: const ValueKey('move-people-count')),
        if (without > 0) ...[
          Text(l10n.movePeopleCountWithout(without), key: const ValueKey('move-people-without')),
          Text(l10n.movePeopleWithoutMeans),
        ],
        const SizedBox(height: AppSpacing.sm),
        AppSearchField(
          fieldKey: const ValueKey('move-people-search'),
          label: l10n.movePeopleSearch,
          onChanged: (text) => setState(() => _sought = text),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (shown.isEmpty) Text(l10n.movePeopleNone, key: const ValueKey('move-people-none')),
        for (final p in shown)
          ListTile(
            key: ValueKey('move-person-${p.memberId}'),
            contentPadding: EdgeInsets.zero,
            title: Text(p.name.isEmpty ? l10n.movePeopleNameless : p.name),
            subtitle: Text(_how(l10n, p)),
          ),
      ],
    );
  }
}
