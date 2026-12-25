// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class to book as the entry of a board and of a calendar file, and what a list of them is narrowed by.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/ui/board/board_file.dart';
import '../../../core/ui/board/board_filters.dart';
import '../../../core/ui/board/board_preferences.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/class_filter.dart';
import '../domain/class_offer.dart';
import 'class_desk.dart';
import 'class_price_words.dart';
import 'session_booking_act.dart';
import 'session_leader_words.dart';

/// What [offer] is on a board: who leads it, in the words of its [activity], and where, its hours there where the
/// reader's clock shows others ([siteTime]), its course, for whom and how many places it has, and then the place the
/// person has in it, or what it costs them.
BoardItem<ClassOffer> classOfferItem(
  AppLocalizations l10n,
  AppFormat format,
  ClassOffer offer, {
  String? siteTime,
  CalendarColour colour = CalendarColour.what,
  ActivityWords? activity,
}) {
  final ClassOffer(:session, :business) = offer;
  final mine = sessionMineText(l10n, format, offer), waits = _waits(offer);
  String said(List<String?> parts) => parts.nonNulls.where((part) => part.isNotEmpty).join(', ');
  return _entry(
    offer,
    detail: [
      said([classLeadersText(l10n, offer, activity: activity), session.roomName, business?.name, siteTime]),
      said([
        offer.course?.title,
        session.level,
        sessionPlacesText(l10n, session),
        if (offer.onRequest) l10n.sessionRequestOnRequest,
      ]),
      (waits ? null : mine) ?? classPriceText(l10n, format, offer.price) ?? '',
    ].join('\n'),
    statusWords: mine,
    tone: switch (colour) {
      CalendarColour.what => offer.classKey,
      CalendarColour.who => session.practitionerId,
      CalendarColour.where => business?.id ?? session.roomName,
    },
  );
}

/// What [classes] can be narrowed by: each choice is offered once they carry two of it.
List<BoardFilterChoice<ClassFilter>> classOfferChoices(
  AppLocalizations l10n,
  List<ClassOffer> classes,
  ClassFilter filter,
) {
  Map<String, String> valuesOf(List<ClassFilterChoice> Function(ClassOffer offer) of) => {
    for (final (:key, :label) in classFilterChoicesOfEach(classes, of)) key: label,
  };
  return [
    BoardFilterChoice<ClassFilter>(
      'service',
      l10n.sessionBookingColumnClass,
      valuesOf((offer) => [(key: offer.classKey, label: offer.session.serviceName)]),
      chosen: filter.service,
      choose: filter.withService,
    ),
    BoardFilterChoice<ClassFilter>(
      'practitioner',
      l10n.sessionTimetablePractitioner,
      // a class with several teachers is found under each
      valuesOf((offer) => [for (final (:id, :name) in offer.teachers) (key: id, label: name)]),
      chosen: filter.practitioner,
      choose: filter.withPractitioner,
    ),
    BoardFilterChoice<ClassFilter>(
      'level',
      l10n.servicesLevel,
      valuesOf((offer) => [(key: offer.session.level, label: offer.session.level)]),
      chosen: filter.level,
      choose: filter.withLevel,
    ),
  ].where((choice) => choice.values.length > 1 || choice.chosen != null).toList();
}

extension ClassFile on ClassDesk {
  /// The classes [offers] that fall on [days] (null: on the day of the first) as a calendar file called [name] (null: as
  /// that class). Each keeps its name in a calendar that already has it, and says who leads it, never what was free that
  /// day.
  Future<void> saveFile(
    BuildContext context,
    WidgetRef ref, {
    required List<ClassOffer> offers,
    DayRange? days,
    String? name,
  }) {
    final zone = ground.zone, l10n = context.l10n;
    final on = days ?? DayRange.single(zone.wallOf(offers.first.session.startsAt).day);
    final events = eventsOf(
      [for (final offer in offers) _entry(offer, detail: leaderNamesJoined(l10n, offer.leaders))],
      days: on,
      zone: zone,
      uid: (item) => uidOf(item.data),
      place: (item) => placeOf(ref, item.data),
    );
    return saveBoardFile(context, ref, events: events, from: on.first, name: name ?? offers.first.session.serviceName);
  }
}

/// Whether the person has yet to pay for a place, to take it, or to get one.
bool _waits(ClassOffer offer) => offer.unpaid || (offer.mine?.state.waits ?? false);

BoardItem<ClassOffer> _entry(ClassOffer offer, {required String detail, String? statusWords, Object? tone}) =>
    BoardItem(
      id: offer.session.id,
      title: offer.session.serviceName,
      placement: Placement(start: offer.session.startsAt, end: offer.session.endsAt),
      data: offer,
      detail: detail,
      status: _waits(offer) ? ItemStatus.waiting : ItemStatus.confirmed,
      statusWords: statusWords ?? '',
      tone: tone,
    );
