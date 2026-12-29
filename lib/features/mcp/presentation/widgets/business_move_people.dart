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
import 'business_move_person.dart';

/// The list of the owner; nothing at all for a business that did not come from another server.
class BusinessMovePeople extends ConsumerWidget {
  const BusinessMovePeople(this.workspaceId, {super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<MovedPeople?>.part(
    value: ref.watch(businessMovePeopleProvider(workspaceId)),
    onRetry: () => ref.read(readMovePeopleAgainProvider)(workspaceId),
    retryKey: const ValueKey('move-people-retry'),
    refusal: (error) => knownRefusalText(context.l10n, error),
    data: (people) => people == null ? const SizedBox.shrink() : _People(workspaceId, people.people, people.ended),
  );
}

/// The count, the search, the [people] and the memberships that were [ended].
class _People extends StatefulWidget {
  const _People(this.workspaceId, this.people, this.ended);

  final String workspaceId;
  final List<MovedPerson> people;
  final List<EndedMembership> ended;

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
        for (final p in shown) BusinessMovePerson(workspaceId: widget.workspaceId, person: p, how: _how(l10n, p)),
        if (widget.ended.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          SectionHeading(l10n.movePeopleEndedTitle),
          for (final (i, e) in widget.ended.indexed)
            ListTile(
              key: ValueKey('move-ended-$i'),
              contentPadding: EdgeInsets.zero,
              title: Text(e.name.isEmpty ? l10n.movePeopleNameless : e.name),
              subtitle: Text(l10n.movePeopleEndedOn(appFormatOf(context).date(e.endedAt), e.reason)),
            ),
        ],
      ],
    );
  }
}
