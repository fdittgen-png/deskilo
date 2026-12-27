// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One booking of mine, drawn as the calendar draws a date: its hours on its business's own clock (the zone named when it is
// not the device's), the place, the business in its colour, where it stands. Check in stands on its line while it can be
// done; a tap reads the booking again from its host and shows it in a sheet, with Check in and Cancel.
//
// Every act goes to the host the row was read from, never to the selected business's. A refusal is said where it was asked,
// in the host's reason, with Try again; the booking stays as it is until its host says otherwise.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../../workspace/providers/operation_context_providers.dart';
import '../../domain/my_reservations.dart';
import '../../domain/my_reservations_composition.dart';
import '../../domain/own_booking_removal.dart';
import '../../domain/reservation.dart';
import '../../providers/reservation_providers.dart';
import '../booking_error_text.dart';
import '../seat_tap/seat_tap_features.dart' show waitingBookingIdsProvider;
import 'my_reservations_body.dart';
import 'my_reservations_layout.dart';

/// The sentence for an action a host refused: a typed refusal or a lost
/// answer in the read's own words, else the host's booking reason, else
/// the plain failure.
String _actionWords(AppLocalizations l10n, Object error) =>
    switch (error) {
      MyReservationsRefused() || TimeoutException() => problemWords(l10n, error),
      _ => bookingErrorText(
          l10n,
          error,
          knownRefusalText(l10n, error) ?? l10n.myReservationsActionFailed,
        ),
    };

enum _Act { checkIn, cancel }

/// What a booking says of itself now, and what can be done about it.
class _Facts {
  /// Read for a build, which follows what changes in it.
  _Facts(BuildContext context, WidgetRef ref, this.entry)
    : l10n = context.l10n,
      format = ref.watch(appFormatProvider),
      now = ref.watch(clockProvider).now(),
      _waiting = ref.watch(waitingBookingIdsProvider).contains(entry.item.id),
      hue = MeTokens.of(context).sourceHueOf(entry.item.workspaceId);

  _Facts._as(_Facts known, MyReservationItem item)
    : l10n = known.l10n,
      format = known.format,
      now = known.now,
      _waiting = known._waiting,
      hue = known.hue,
      entry = MyReservationEntry(item: item, source: known.entry.source, zone: known.entry.zone);

  final MyReservationEntry entry;
  final AppLocalizations l10n;
  final AppFormat format;
  final DateTime now;
  final Color hue;
  final bool _waiting;

  /// The same booking as its host answers for it now.
  _Facts with_(MyReservationItem? item) => item == null ? this : _Facts._as(this, item);

  MyReservationItem get item => entry.item;

  String get place => item.placeLabel.isEmpty ? l10n.myReservationsUnnamedPlace : item.placeLabel;

  String get kind => myReservationKindWords(l10n, item.placeKind);

  String get stands => myReservationStatusWords(l10n, item.status, waiting: _waiting);

  MeStanding get standing => switch (item.status) {
    ReservationStatus.cancelled => MeStanding.over,
    ReservationStatus.reserved when _waiting => MeStanding.waiting,
    _ when !item.endsAt.isAfter(now) => MeStanding.past,
    ReservationStatus.checkedIn => MeStanding.here,
    ReservationStatus.completed || ReservationStatus.released => MeStanding.past,
    ReservationStatus.reserved => MeStanding.settled,
  };

  /// Whether it is still to come, so that it can be given back.
  bool get open => item.status == ReservationStatus.reserved && item.endsAt.isAfter(now);

  /// Whether the business alone ends it: a place rented out to the person. This list is read from many businesses without
  /// the person's rights in each, so here they are the one who rents, also where they work at the desk.
  bool get kept => open && rentalKeptByBusiness(rented: item.rented, manages: false, managesBilling: false);

  bool get canCheckIn => open && DateUtils.isSameDay(entry.day, entry.wall(now));

  /// [instant] on the wall clock of its business.
  String at(DateTime instant) => format.wallTime(entry.wall(instant));

  /// Its last day, where that is another one than its first; a booking that ends at midnight ends on the day before.
  DateTime? get lastDay {
    final last = entry.wall(item.endsAt.subtract(const Duration(microseconds: 1)));
    return DateUtils.isSameDay(last, entry.day) ? null : last;
  }

  /// Its day and its hours.
  String get when => '${myReservationDay(format, entry.wall(item.startsAt))}, ${at(item.startsAt)} – $until';

  /// When it ends, with the day where that is another one.
  String get until => lastDay == null
      ? at(item.endsAt)
      : '${myReservationDay(format, entry.wall(item.endsAt))}, ${at(item.endsAt)}';
}

/// Asks an act of the host [entry] was read from. A refusal stays in sight where it was asked.
mixin _Acting<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  MyReservationsQuery get query;
  MyReservationEntry get entry;

  bool busy = false;

  /// What was refused, and why.
  (_Act, Object)? refused;

  /// Whether it was done.
  Future<bool> run(_Act act) async {
    final composer = ref.read(myReservationsComposerProvider(query).notifier), l10n = context.l10n;
    // the row may have left its tab when the answer comes, and the sheet the page
    final page = AppSnack.pageOf(context);
    setState(() {
      busy = true;
      refused = null;
    });
    try {
      await switch (act) {
        _Act.checkIn => composer.checkIn(entry.source, entry.item.id),
        _Act.cancel => composer.cancel(entry.source, entry.item.id),
      };
    } on Object catch (error, st) {
      TraceLogger.instance.warn(
        'reservations',
        'a host refused an action on my reservation',
        error: error,
        stackTrace: st,
      );
      if (!mounted) return false;
      setState(() {
        busy = false;
        refused = (act, error);
      });
      return false;
    }
    if (page.mounted) {
      AppSnack.success(page, switch (act) {
        _Act.checkIn => l10n.myReservationsCheckInDone,
        _Act.cancel => l10n.myReservationsCancelDone,
      });
    }
    if (mounted) setState(() => busy = false);
    return true;
  }
}

class MyReservationCard extends ConsumerStatefulWidget {
  const MyReservationCard({super.key, required this.entry, required this.query});

  final MyReservationEntry entry;

  /// The composition the row belongs to: its actions go through it.
  final MyReservationsQuery query;

  @override
  ConsumerState<MyReservationCard> createState() => _MyReservationCardState();
}

class _MyReservationCardState extends ConsumerState<MyReservationCard> with _Acting {
  @override
  MyReservationsQuery get query => widget.query;
  @override
  MyReservationEntry get entry => widget.entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, facts = _Facts(context, ref, entry), item = entry.item;
    final zone = entry.foreignZone;
    return KeyedSubtree(
      key: ValueKey('my-reservation-${item.id}'),
      child: MeEntry(
        key: ValueKey('my-reservation-view-${item.id}'),
        title: facts.place,
        hue: facts.hue,
        standing: facts.standing,
        from: facts.at(item.startsAt),
        to: facts.lastDay == null ? facts.until : null,
        lines: [
          if (facts.lastDay != null) Text(l10n.scheduleUntil(facts.until)),
          Text([facts.kind, item.workspaceName].where((words) => words.isNotEmpty).join(' · ')),
          MeStandingWords(facts.stands, key: ValueKey('my-reservation-status-${item.id}'), standing: facts.standing),
          if (zone != null)
            Text(l10n.myReservationsTimesIn(zone), key: ValueKey('my-reservation-zone-${item.id}')),
          if (facts.kept) Text(l10n.bookingRentedByBusiness, key: ValueKey('my-reservation-rented-${item.id}')),
          if (refused case (final act, final why))
            MeLineProblem(
              _actionWords(l10n, why),
              key: ValueKey('my-reservation-failed-${item.id}'),
              action: l10n.commonRetry,
              onAction: () => run(act),
            ),
        ],
        button: facts.canCheckIn
            ? FilledButton.tonal(
                key: ValueKey('my-reservation-checkin-${item.id}'),
                onPressed: busy ? null : () => run(_Act.checkIn),
                child: Text(l10n.myReservationsCheckIn),
              )
            : null,
        onTap: () => _showSheet(context, query: query, entry: entry),
      ),
    );
  }
}

/// View: the booking read again from its own host, in a sheet.
Future<void> _showSheet(
  BuildContext context, {
  required MyReservationsQuery query,
  required MyReservationEntry entry,
}) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ViewSheet(query: query, entry: entry),
    );

class _ViewSheet extends ConsumerStatefulWidget {
  const _ViewSheet({required this.query, required this.entry});

  final MyReservationsQuery query;
  final MyReservationEntry entry;

  @override
  ConsumerState<_ViewSheet> createState() => _ViewSheetState();
}

class _ViewSheetState extends ConsumerState<_ViewSheet> with _Acting {
  late Future<MyReservationItem> _read = _load();

  @override
  MyReservationsQuery get query => widget.query;
  @override
  MyReservationEntry get entry => widget.entry;

  Future<MyReservationItem> _load() => ref
      .read(myReservationsComposerProvider(query).notifier)
      .view(entry.source, entry.item.id);

  /// Does [act] and puts the sheet away: the list says what the booking is now.
  Future<void> _do(_Act act) async {
    if (await run(act) && mounted) Navigator.of(context).pop();
  }

  Future<void> _cancel(_Facts facts) async {
    final invoice =
        await ref.read(myReservationsComposerProvider(query).notifier).invoiceOf(entry.source, entry.item.id);
    if (!mounted) return;
    if (await _agrees(facts, invoice) && mounted) await _do(_Act.cancel);
  }

  /// Asks before the booking is cancelled: which one it is, and the [invoice] its rent stands on.
  Future<bool> _agrees(_Facts facts, String? invoice) async {
    final l10n = context.l10n;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.myReservationsCancelTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: MeSpace.s3,
            children: [
              Text(
                '${[facts.place, facts.item.workspaceName].where((words) => words.isNotEmpty).join(' · ')}\n${facts.when}',
              ),
              if (invoice == null)
                Text(l10n.myReservationsCancelBody)
              else
                Text(l10n.rentalCancelOnInvoice(invoice), key: const ValueKey('my-reservation-cancel-invoice')),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('my-reservation-cancel-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.myReservationsKeep),
          ),
          FilledButton(
            key: const ValueKey('my-reservation-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.myReservationsCancel),
          ),
        ],
      ),
    );
    return agreed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    // what the list says of it, until its host has answered
    final listed = _Facts(context, ref, entry);
    return FutureBuilder<MyReservationItem>(
      future: _read,
      builder: (context, read) => _sheet(context, listed.with_(read.data), read),
    );
  }

  Widget _sheet(BuildContext context, _Facts facts, AsyncSnapshot<MyReservationItem> read) {
    final l10n = context.l10n, gone = read.error;
    return MeSheet(
      key: const ValueKey('my-reservation-sheet'),
      title: facts.place,
      face: MeFace.sign(myReservationKindIcon(facts.item.placeKind), hue: facts.hue),
      closeKey: const ValueKey('my-reservation-sheet-close'),
      reading: read.connectionState != ConnectionState.done,
      button: gone == null && facts.open && (facts.canCheckIn || !facts.kept) ? _acts(l10n, facts) : null,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (gone != null)
              MeNotice(
                key: const ValueKey('my-reservation-sheet-failed'),
                icon: Icons.error_outline,
                text: _actionWords(l10n, gone),
                action: l10n.commonRetry,
                onAction: () {
                  final again = _load();
                  setState(() {
                    _read = again;
                  });
                },
              )
            else
              ..._said(l10n, facts),
            if (refused case (final act, final why))
              MeNotice(
                key: ValueKey('my-reservation-failed-${entry.item.id}'),
                icon: Icons.error_outline,
                text: _actionWords(l10n, why),
                action: l10n.commonRetry,
                onAction: () => unawaited(_do(act)),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _said(AppLocalizations l10n, _Facts facts) {
    final item = facts.item, zone = facts.entry.foreignZone, t = MeTokens.of(context);
    return [
      MeFact(
        Icons.schedule,
        facts.when,
        key: ValueKey('my-reservation-times-${item.id}'),
      ),
      if (zone != null) MeFact(Icons.public, l10n.myReservationsTimesIn(zone)),
      MeFact.faced(
        BusinessFace(
          id: item.workspaceId,
          name: item.workspaceName,
          here: ref.watch(personalContextProvider).value?.homeInstallationId == facts.entry.source,
          size: MeFact.faceSize,
        ),
        item.workspaceName,
      ),
      if (facts.kind.isNotEmpty) MeFact(Icons.label_outline, facts.kind),
      MeFact(
        facts.standing.sign ?? Icons.event_available_outlined,
        facts.stands,
        color: facts.standing == MeStanding.here ? t.states.success : null,
      ),
      if (facts.kept) MeFact(Icons.info_outline, l10n.bookingRentedByBusiness),
      if (item.checkedInAt case final at?) MeFact(Icons.login_rounded, l10n.myReservationsCheckedInAt(facts.at(at))),
      if (item.checkedOutAt case final at?) MeFact(Icons.logout_rounded, l10n.myReservationsCheckedOutAt(facts.at(at))),
    ];
  }

  Widget _acts(AppLocalizations l10n, _Facts facts) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MeSpace.s2,
    children: [
      if (facts.canCheckIn)
        FilledButton(
          key: const ValueKey('my-reservation-sheet-checkin'),
          onPressed: busy ? null : () => _do(_Act.checkIn),
          child: Text(l10n.myReservationsCheckIn),
        ),
      if (!facts.kept)
        OutlinedButton(
          key: ValueKey('my-reservation-cancel-${entry.item.id}'),
          onPressed: busy ? null : () => unawaited(_cancel(facts)),
          child: Text(l10n.myReservationsCancel),
        ),
    ],
  );
}
