// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a person may book, on the app's board: a day with the strip of days above it on a phone, a week at the desk,
// each as a list whose lines carry the one act of their class, or as a calendar. A tap on a class says the rest
// (class_offer_details.dart). Where the classes come from and what is done with them is the desk's (class_desk.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/app_board.dart';
import '../../../core/ui/board/board_filters.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/empty_state.dart';
import '../domain/class_filter.dart';
import '../domain/class_offer.dart';
import '../domain/session_booking.dart';
import '../providers/session_booking_providers.dart' show appointmentBookedAtProvider;
import 'class_desk.dart';
import 'class_offer_details.dart';
import 'class_offer_item.dart';
import 'session_booking_act.dart';

class ClassOffersBoard extends ConsumerStatefulWidget {
  const ClassOffersBoard({required this.desk, required this.name, this.day, this.asked, this.nothing, super.key});

  final ClassDesk desk;

  /// What a calendar file of the classes is called.
  final String name;

  /// The day the address asks for.
  final Day? day;

  /// The class it asks for, by its own id or that of the person's place in it: it is opened.
  final String? asked;

  /// What is said where there is no class, instead of the desk's own words: the way to an appointment.
  final String? nothing;

  @override
  ConsumerState<ClassOffersBoard> createState() => _ClassOffersBoardState();
}

class _ClassOffersBoardState extends ConsumerState<ClassOffersBoard> {
  /// Made once the classes are read, on the day of the one this person comes for.
  BoardController? _board;
  var _filter = ClassFilter.none;

  /// The day of an appointment booked or moved from this page, where it stands from then on.
  Day? _bookedOn;

  /// The page holds the acts, not the line of a class: a notice still offers to take one back once its line is gone.
  late final _acts = widget.desk.acts(context, ref);

  ClassGround get _ground => widget.desk.ground;

  @override
  void dispose() {
    _board?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appointmentBookedAtProvider, (_, at) {
      if (at == null) return;
      final day = _bookedOn = _ground.zone.wallOf(at).day;
      _board?.goTo(day);
    });
    final desk = widget.desk, offers = desk.watch(ref), classes = offers.classes;
    void again() => desk.readAgain(ref);
    if (classes == null) {
      return AsyncReadBody(value: offers.read, onRetry: again, data: (_) => const SizedBox.shrink());
    }
    final above = desk.above(context, ref);
    if (classes.isEmpty) {
      return Column(
        children: [
          ?above,
          Expanded(
            child: EmptyState(
              key: const ValueKey('session-booking-none'),
              icon: Icons.event_available_outlined,
              title: widget.nothing ?? desk.nothing(context, ref),
            ),
          ),
        ],
      );
    }
    final board = _board ??= _openOn(classes), l10n = context.l10n, format = desk.formatOf(context);
    final shown = [
      for (final offer in classes)
        if (offer.keptBy(_filter)) offer,
    ];
    final choices = classOfferChoices(l10n, classes, _filter);
    return AppBoard<ClassOffer>(
      key: const ValueKey('session-booking'),
      controller: board,
      read: offers.read,
      items: [
        for (final offer in shown)
          classOfferItem(
            l10n,
            format,
            offer,
            siteTime: desk.siteTimeOf(context, ref, offer),
            colour: _ground.colour,
            activity: desk.activityOf(ref, offer),
          ),
      ],
      onRetry: again,
      zone: _ground.zone,
      words: desk.wordsOf,
      compact: _ground.compact,
      options: _ground.options.copyWith(creates: false),
      hours: _ground.hours,
      onOpen: (item) => _show(item.id),
      action: (context, item) => switch (_acts.of(item.data)) {
        final kind? => SessionBookingAct(kind: kind, offer: item.data, acts: _acts, format: format),
        null => null,
      },
      sign: (item) => item.data.booked ? Icons.check : null,
      filters: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (above != null) Padding(padding: AppSpacing.lgH, child: above),
          // recorder-key-exempt: each choice in use has its own key
          BoardFilterLine(inUse: choicesInUse(l10n, choices), onChanged: _narrow),
        ],
      ),
      tools: [
        if (choices.isNotEmpty)
          BoardTool(
            toolKey: 'filters',
            icon: Icons.filter_list,
            label: l10n.calendarFilters,
            onPressed: () => unawaited(
              openBoardFilters(
                context,
                filter: _filter,
                fields: choiceFields<ClassFilter>((filter) => classOfferChoices(l10n, classes, filter)),
                // recorder-key-exempt: each field of the sheet has its own key
                onChanged: _narrow,
              ),
            ),
            place: BoardToolPlace.beside,
          ),
        BoardTool(
          toolKey: 'calendar-file',
          icon: Icons.download_outlined,
          label: l10n.meCalendarDownload,
          onPressed: () => unawaited(desk.saveFile(context, ref, offers: shown, days: board.range, name: widget.name)),
        ),
      ],
    );
  }

  /// Opens on the class the address names, else on its day, else where a place is held for the person, else on the first
  /// class to come.
  BoardController _openOn(List<ClassOffer> classes) {
    ClassOffer? where(bool Function(ClassOffer offer) test) => classes.where(test).firstOrNull;
    final asked = switch (widget.asked) {
      final id? => where((offer) => offer.session.id == id || offer.mine?.id == id),
      null => null,
    };
    final first =
        asked ??
        where((offer) => offer.mine?.state == SessionBookingState.offered) ??
        classes.reduce((a, b) => b.session.startsAt.isBefore(a.session.startsAt) ? b : a);
    final board = BoardController(
      anchor: _bookedOn ?? (asked == null ? widget.day : null) ?? _ground.zone.wallOf(first.session.startsAt).day,
      period: widget.desk.firstPeriod(ref, wide: WindowClass.of(context).atLeast(WindowClass.expanded)),
      form: BoardForm.list,
      firstWeekday: _ground.options.firstWeekday,
    );
    void read() => widget.desk.readUntil(ref, _ground.zone.instantOf(board.range.last + 1, 0));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      read();
      if (asked != null) _show(asked.session.id);
    });
    return board..addListener(read);
  }

  void _narrow(ClassFilter next) => setState(() => _filter = next);

  void _show(String id) => unawaited(openClassOffer(context, desk: widget.desk, classId: id));
}
