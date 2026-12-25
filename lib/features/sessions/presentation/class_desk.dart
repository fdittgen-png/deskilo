// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the classes of a board are read and booked. Two desks: a business's own (business_class_desk.dart), and the
// directory in Me of every business that shows its classes to the person (directory_class_desk.dart). The board, the details
// of a class and its button are the same for both.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/ui/board/board_preferences.dart';
import '../domain/class_offer.dart';
import '../providers/class_offer_providers.dart' show ClassOffers;
import 'session_booking_act.dart';

/// How a desk's board counts days and hours, and what a colour stands for.
typedef ClassGround = ({BoardZone zone, OpenHours hours, BoardOptions options, bool compact, CalendarColour colour});

abstract interface class ClassDesk {
  ClassGround get ground;

  /// How many days its board opens on, in a [wide] window or a narrow one.
  BoardPeriod firstPeriod(WidgetRef ref, {required bool wide});

  /// The classes as the person of this desk sees them, read again whenever what they are made of changes.
  ClassOffers watch(WidgetRef ref);

  void readAgain(WidgetRef ref);

  /// Reads on until the classes before [until] are known, where they are not all read at once.
  void readUntil(WidgetRef ref, DateTime until);

  /// What the person does with a class, said on the page of [context].
  ClassActs acts(BuildContext context, WidgetRef ref);

  /// Days, times and amounts as whoever reads this desk's page reads them, and the board's words in the same form.
  AppFormat formatOf(BuildContext context);
  BoardWords wordsOf(BuildContext context);

  /// The time on the clock of the business of [offer] where the reader's own shows another; null where they agree.
  String? otherClockOf(BuildContext context, WidgetRef ref, ClassOffer offer);

  /// The activity the class of [offer] belongs to, for the words said of it; null for none, and where the desk's reader
  /// is told of none.
  ActivityWords? activityOf(WidgetRef ref, ClassOffer offer);

  /// The hours of [offer] at its business, short enough for an entry of a list, where the reader's own clock shows others.
  String? siteTimeOf(BuildContext context, WidgetRef ref, ClassOffer offer);

  /// Said in place of a board while there is no class to come.
  String nothing(BuildContext context, WidgetRef ref);

  /// Where the class of [offer] is, and what it is called in every calendar file.
  String placeOf(WidgetRef ref, ClassOffer offer);
  String uidOf(ClassOffer offer);

  /// What stands above the board; null for nothing.
  Widget? above(BuildContext context, WidgetRef ref);
}

/// What a person does with a class.
abstract interface class ClassActs {
  /// What the one button of [offer] does; null where the class has none.
  SessionActKind? of(ClassOffer offer);

  /// Does it.
  Future<void> run(ClassOffer offer);

  /// Whether the person's place in [offer] can go to another date now, and its move there: true once it stands there.
  bool moves(ClassOffer offer);
  Future<bool> move(ClassOffer offer, ClassOffer to);

  /// What else its details offer.
  List<Widget> more(ClassOffer offer);
}
