// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class's card in the directory says before anything is done with it: the class, its business, who it is with, when
// it is, its places and its price.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/class_feed.dart';
import 'session_leader_words.dart';

/// The facts of [row], one on each line, on the clock of [format].
class ClassCardFacts extends StatelessWidget {
  const ClassCardFacts({super.key, required this.row, required this.format});

  final ClassListing row;
  final AppFormat format;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.service, style: Theme.of(context).textTheme.titleMedium),
        if (row.name case final business?) Text(business),
        if (leadersSentence(l, row.leaderNames) case final who?) Text(who, key: ValueKey('class-leaders-${row.id}')),
        Text('${format.datesAndTime(DateShape.weekdayDate, row.start)} – ${format.time(row.end)}'),
        Text('${l.sessionBookingPlacesLeft(row.left)} · ${l.sessionRoomCapacity} ${row.capacity}'),
        if (row.price > 0) Text('${format.money(row.price, currency: row.currency)} · ${l.classRequiresPass}'),
      ],
    );
  }
}
