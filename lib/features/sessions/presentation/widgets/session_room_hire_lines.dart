// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of a room where a practitioner reserves it, where the reservation is read, and where it is cancelled. Its
// practitioner and whoever sees the finances read the price; somebody who manages the services without them reads that one
// applies. A price that cannot be read is said with Try again, never left out.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart' show FieldProblem;
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import '../../domain/session_room_hire.dart';
import '../../domain/session_room_reservations.dart';
import '../../providers/session_room_hire_providers.dart';
import '../session_room_hire_words.dart';
import '../session_room_reserve_fields.dart' show RoomReserveDraft;

/// The lines of a price under one another, the first of them standing out.
class _Lines extends StatelessWidget {
  const _Lines(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, line) in lines.indexed) Text(line, style: i == 0 ? Theme.of(context).textTheme.titleMedium : null),
    ],
  );
}

/// What the reservation in the sheet would cost, read before it is confirmed. Nothing while rooms are not hired out, or
/// before [ask] can be put.
class RoomReservePrice extends ConsumerWidget {
  const RoomReservePrice({required this.ask, super.key});

  final RoomHireAsk? ask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asked = ask;
    if (asked == null || !ref.watch(roomsHiredOutProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AsyncReadBody<RoomHireQuote>.part(
          value: ref.watch(roomHireQuoteProvider(asked)),
          onRetry: () => ref.invalidate(roomHireQuoteProvider(asked)),
          retryKey: const ValueKey('room-hire-price-retry'),
          refusal: (error) => knownRefusalText(l10n, error),
          data: (quote) => _Lines(key: const ValueKey('room-hire-price'), switch (quote) {
            RoomHireNothing() => [l10n.sessionRoomHireNothing],
            RoomHireHidden() => [l10n.sessionRoomHireHidden],
            RoomHirePriced(:final terms) => [
              ...roomHirePriceLines(l10n, format, terms),
              roomHireCancelLine(l10n, format, terms, startsAt: asked.from, now: ref.watch(clockProvider).now()),
            ],
          }),
        ),
        const FieldProblem(fieldKey: RoomReserveDraft.priceField),
      ],
    );
  }
}

/// How much of the price of a reservation its reader may know.
enum _HireRead { price, thatOneApplies, nothing }

/// What the caller may read of the price of [hold]: all of it as its practitioner or with the finances, that there is one
/// as whoever manages the services.
_HireRead _hireRead(WidgetRef ref, RoomHold hold) {
  if (hold.details?.purpose != RoomPurpose.ownWork) return _HireRead.nothing;
  final held = ref.watch(myPermissionsProvider);
  if (hold.mine || held.contains(WorkspacePermission.viewFinances)) return _HireRead.price;
  return held.contains(WorkspacePermission.manageServices) && ref.watch(roomsHiredOutProvider)
      ? _HireRead.thatOneApplies
      : _HireRead.nothing;
}

/// The price kept with a reservation: what it costs, what it cost before it was moved, what is charged for it. Nothing for
/// one without a price.
class RoomHoldPrice extends ConsumerWidget {
  const RoomHoldPrice({required this.workspaceId, required this.hold, required this.details, super.key});

  final String workspaceId;
  final RoomHold hold;
  final RoomHoldDetails details;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (_hireRead(ref, hold)) {
    _HireRead.nothing => const SizedBox.shrink(),
    _HireRead.price => _kept(context, ref),
    _HireRead.thatOneApplies => _hidden(context, ref),
  };

  Widget _kept(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final of = (workspaceId: workspaceId, reservationId: details.reservationId);
    return AsyncReadBody<RoomHireRecord>.part(
      value: ref.watch(roomHireRecordProvider(of)),
      onRetry: () => ref.invalidate(roomHireRecordProvider(of)),
      retryKey: const ValueKey('room-hold-price-retry'),
      refusal: (error) => knownRefusalText(l10n, error),
      data: (record) {
        final lines = _keptLines(l10n, format, record, ref.watch(clockProvider).now());
        return lines.isEmpty ? const SizedBox.shrink() : _spaced(_Lines(key: const ValueKey('room-hold-price'), lines));
      },
    );
  }

  /// What [record] says to its reader at [now].
  List<String> _keptLines(AppLocalizations l10n, AppFormat format, RoomHireRecord record, DateTime now) => [
    if (record.terms case final terms?) ...[
      ...roomHirePriceLines(l10n, format, terms),
      if (record.cancelNowMinor case final due?)
        // whoever holds it and is late reads the amount cancelling costs them; everyone else reads the terms
        (hold.mine && due > 0 ? roomCancelCostWords(l10n, format, record, details) : null) ??
            roomHireCancelLine(l10n, format, terms, startsAt: details.startsAt, now: now),
    ],
    for (final before in record.earlier)
      l10n.sessionRoomHireEarlier(format.money(before.amountMinor, currency: before.currency)),
    if (record.charge case final charge?) ...roomHireChargeLines(l10n, format, charge),
  ];

  /// Whether a price applies is what the server answers about the reservation as it stands.
  Widget _hidden(BuildContext context, WidgetRef ref) {
    final ask = (
      workspaceId: workspaceId,
      roomId: hold.roomId,
      from: details.startsAt,
      to: details.endsAt,
      practitionerId: null,
      reservationId: details.reservationId,
    );
    return AsyncReadBody<RoomHireQuote>.part(
      value: ref.watch(roomHireQuoteProvider(ask)),
      onRetry: () => ref.invalidate(roomHireQuoteProvider(ask)),
      retryKey: const ValueKey('room-hold-price-retry'),
      refusal: (error) => knownRefusalText(context.l10n, error),
      data: (quote) => quote is RoomHireNothing
          ? const SizedBox.shrink()
          : _spaced(_Lines(key: const ValueKey('room-hold-price'), [context.l10n.sessionRoomHireHidden])),
    );
  }

  static Widget _spaced(Widget lines) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const FormGap(), lines]);
}
