// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One class with all a person wants to know before they book it, what they can do with it, and the other dates of the same
// class with theirs: whoever comes every week books week after week from here. A booked class goes to another date in the
// same place: the dates then offer to take it, and what was moved can be taken back.
import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart' show WordsAndButton;

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/motion/motion.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/scoped_messenger.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../domain/class_offer.dart';
import '../providers/class_whatsapp_place.dart';
import 'business_class_desk.dart';
import 'class_desk.dart';
import 'class_offer_item.dart';
import 'class_price_words.dart';
import 'session_booking_act.dart';

/// Opens the class [classId] beside the page, or over it where there is no room beside.
Future<void> openClassOffer(BuildContext context, {required ClassDesk desk, required String classId}) => showTask<void>(
  context,
  size: TaskSize.standard,
  // the notices of what is done here are said here
  builder: (_) => ScopedMessenger(
    child: ClassOfferDetails(desk: desk, classId: classId),
  ),
);

class ClassOfferDetails extends ConsumerStatefulWidget {
  const ClassOfferDetails({required this.desk, required this.classId, super.key});

  final ClassDesk desk;

  /// The class by its own id, or by that of the person's place in it.
  final String classId;

  @override
  ConsumerState<ClassOfferDetails> createState() => _ClassOfferDetailsState();
}

class _ClassOfferDetailsState extends ConsumerState<ClassOfferDetails> {
  /// The class shown: another one once the booking has moved to it.
  late String _id = widget.classId;

  /// As it was read last: a class that is gone meanwhile still says what it was.
  ClassOffer? _read;

  /// Whether the other dates are those the booking can go to.
  bool _choosing = false;

  /// Where the class shown is told, and where its other dates begin.
  final _told = GlobalKey(), _dates = GlobalKey();
  late final _acts = widget.desk.acts(context, ref);

  /// Brings [part] into sight once it is drawn as it now is.
  void _show(GlobalKey part) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (part.currentContext case final there?) {
      unawaited(Scrollable.ensureVisible(there, duration: motionDuration(there, MotionTokens.standard)));
    }
  });

  @override
  Widget build(BuildContext context) {
    final offers = widget.desk.watch(ref);
    // what the page may no longer know, as a teacher's name once the app is filmed, is gone here too
    if (offers.classes == null || !ref.watch(keepsShownPeopleProvider)) _read = null;
    // empty-ok: while nothing is read the body below says how the read stands
    final classes = offers.classes ?? const <ClassOffer>[];
    final now = classes.where((offer) => offer.session.id == _id || offer.mine?.id == _id).firstOrNull;
    if (now != null) {
      _read = now;
      _id = now.session.id;
    }
    final offer = _read;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: AppSpacing.lg, top: AppSpacing.sm, end: AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: offer == null
                        ? const SizedBox.shrink()
                        : Semantics(
                            header: true,
                            child: Text(offer.session.serviceName, style: Theme.of(context).textTheme.titleLarge),
                          ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            Expanded(
              child: offer == null
                  ? AsyncReadBody(
                      value: offers.read,
                      onRetry: () => widget.desk.readAgain(ref),
                      data: (_) => Center(child: Text(widget.desk.nothing(context, ref))),
                    )
                  : _details(offer, here: now != null, classes: classes),
            ),
          ],
        ),
      ),
    );
  }

  /// All about [offer]; one that is no longer [here] among [classes] only says what it was.
  Widget _details(ClassOffer offer, {required bool here, required List<ClassOffer> classes}) {
    final l10n = context.l10n, format = widget.desk.formatOf(context);
    // a class found in the directory belongs to a business of its own, with a time of its own
    final now = switch (offer.business?.id) {
      null => ref.watch(clockProvider).now(),
      final id => ref.watch(nowOfProvider)(id),
    };
    final movable = here && _acts.moves(offer), choosing = _choosing && movable;
    final others = [
      for (final other in offer.otherDates(classes, now))
        if (!choosing || other.takesMoved) other,
    ];
    return SingleChildScrollView(
      key: const ValueKey('class-offer'),
      padding: AppSpacing.gutterAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            key: _told,
            children: _facts(offer, format, here: here, now: now),
          ),
          if (here)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  ?_button(offer, format),
                  ..._acts.more(offer),
                  if (movable && !choosing)
                    OutlinedButton(
                      key: const ValueKey('class-move-start'),
                      onPressed: () {
                        setState(() => _choosing = true);
                        _show(_dates);
                      },
                      child: Text(l10n.classMoveStart),
                    ),
                  if (offer.booked)
                    TextButton.icon(
                      key: const ValueKey('class-offer-calendar'),
                      onPressed: () => unawaited(widget.desk.saveFile(context, ref, offers: [offer])),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(l10n.classAddToCalendar),
                    ),
                ],
              ),
            ),
          // the groups are those of the open business; a class of another one is met in the directory only
          if (widget.desk is BusinessClassDesk)
            ref.watch(classWhatsappPlaceProvider)(
              sessionForWhatsapp(offer.session, when: sessionWhenText(format, offer.session), gone: !here),
            ),
          if (others.isNotEmpty || choosing) ...[
            const Divider(),
            _datesTitle(choosing: choosing),
            if (others.isEmpty) Text(l10n.classMoveNone, key: const ValueKey('class-move-none')),
            for (final other in others)
              _DateLine(
                key: ValueKey('class-date-${other.session.id}'),
                // they are of the next weeks: a year would only take their room
                when: sessionWhenText(format, other.session, day: DateShape.weekdayMonthDay),
                about: _about(other, offer, format),
                act: choosing
                    // recorder-key-exempt: its button carries the key class-move-<id>
                    ? _MoveHere(offer: other, format: format, onPressed: () => unawaited(_move(offer, other)))
                    : _button(other, format),
              ),
          ],
        ],
      ),
    );
  }

  /// The name of the dates below or, while one of them is being chosen, the question and the way out of it.
  Widget _datesTitle({required bool choosing}) {
    final l10n = context.l10n;
    return OverflowBar(
      key: _dates,
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Semantics(
            header: true,
            child: Text(
              choosing ? l10n.classMoveWhich : l10n.classOtherDates,
              key: const ValueKey('class-dates-title'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        if (choosing)
          TextButton(
            key: const ValueKey('class-move-keep'),
            // the button that asked for the choice is gone, and the keyboard was on it
            autofocus: true,
            onPressed: () => setState(() => _choosing = false),
            child: Text(l10n.classMoveKeep),
          ),
      ],
    );
  }

  Widget? _button(ClassOffer offer, AppFormat format) => switch (_acts.of(offer)) {
    final kind? => SessionBookingAct(kind: kind, offer: offer, acts: _acts, format: format),
    null => null,
  };

  /// What there is to know of the class; how it stands for the person only while it is [here].
  List<Widget> _facts(ClassOffer offer, AppFormat format, {required bool here, required DateTime now}) {
    final l10n = context.l10n, session = offer.session, deadline = offer.mine?.cancelDeadline;
    final places = sessionPlacesText(l10n, session);
    return [
      _Fact(Icons.schedule, sessionWhenText(format, session)),
      if (widget.desk.otherClockOf(context, ref, offer) case final there?)
        _Fact(Icons.public, there, key: const ValueKey('class-offer-there')),
      _Fact(Icons.person_outline, classLeadersText(l10n, offer, activity: widget.desk.activityOf(ref, offer))),
      if (session.roomName.isNotEmpty) _Fact(Icons.place_outlined, session.roomName),
      if (offer.business case final business? when business.name.isNotEmpty)
        _Fact.faced(
          BusinessFace(id: business.id, name: business.name, here: false, size: _Fact.signSize),
          business.name,
        ),
      if (offer.course case final course?)
        _Fact(Icons.event_repeat_outlined, course.title, key: const ValueKey('class-offer-course')),
      if (session.level.isNotEmpty) _Fact(Icons.stairs_outlined, session.level),
      if (here) ...[
        _Fact(
          Icons.event_seat_outlined,
          [places, if (offer.onRequest) l10n.sessionRequestOnRequest].join(', '),
          key: ValueKey('session-places-${session.id}'),
        ),
        if (classPriceText(l10n, format, offer.price) case final price?)
          _Fact(Icons.sell_outlined, price, key: ValueKey('session-price-${session.id}')),
        if (sessionMineText(l10n, format, offer) case final mine?)
          _Fact(offer.booked ? Icons.check : Icons.hourglass_top, mine, key: ValueKey('session-mine-${session.id}')),
        if (offer.booked && deadline != null && deadline.isAfter(now))
          _Fact(
            Icons.event_busy_outlined,
            l10n.meCommitmentCancelBy(format.datesAndTime(DateShape.weekdayDate, deadline)),
          ),
      ],
    ];
  }

  /// What is said of another date: who leads it and where, if not as the class shown, then as in the list.
  String _about(ClassOffer other, ClassOffer shown, AppFormat format) {
    final l10n = context.l10n, session = other.session;
    return [
      if (!listEquals(other.leaders, shown.leaders)) classLeadersText(l10n, other, activity: widget.desk.activityOf(ref, other)),
      if (session.roomName != shown.session.roomName) session.roomName,
      sessionMineText(l10n, format, other) ?? sessionPlacesText(l10n, session),
    ].where((part) => part.isNotEmpty).join(', ');
  }

  Future<void> _move(ClassOffer offer, ClassOffer to) async {
    if (!await _acts.move(offer, to) || !mounted) return;
    setState(() {
      _id = to.session.id;
      _choosing = false;
    });
    _show(_told);
  }
}

class _Fact extends StatelessWidget {
  const _Fact(IconData this.icon, this.text, {super.key}) : face = null;

  /// Which business it is, told by its [face] in the place of a sign.
  const _Fact.faced(Widget this.face, this.text) : icon = null;

  /// How large a sign is, and a face in its place.
  static const double signSize = 20;

  final IconData? icon;
  final Widget? face;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.md,
      children: [
        face ?? Icon(icon, size: signSize, color: Theme.of(context).colorScheme.onSurfaceVariant),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

/// Another date of the class: when, what is said of it, and its button.
class _DateLine extends StatelessWidget {
  const _DateLine({required this.when, required this.about, required this.act, super.key});

  final String when;
  final String about;
  final Widget? act;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: WordsAndButton(
        words: MergeSemantics(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(when, style: theme.textTheme.bodyLarge),
                Text(about, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        button: act,
      ),
    );
  }
}

class _MoveHere extends StatelessWidget {
  const _MoveHere({required this.offer, required this.format, required this.onPressed});

  final ClassOffer offer;
  final AppFormat format;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, word = l10n.classMoveHere;
    return FilledButton.tonal(
      key: ValueKey('class-move-${offer.session.id}'),
      onPressed: onPressed,
      child: Text(word, semanticsLabel: l10n.sessionActOn(word, classSpokenName(l10n, format, offer))),
    );
  }
}
