// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms Studio Brighton hires out: Emil pays for the ones he uses for his own clients, 18.00 an hour for the Treatment
// room and 30.00 for Studio A. Last month he hired the Treatment room for three hours, 54.00, and the studio gave him
// Studio A for two hours a week later, 60.00; both stand on the one invoice of that month's end, 114.00, which he reads as
// its customer. What his own clients pay him is nowhere in the studio's books. The figures are fixed so that the journey
// reconciles them; the studio is registered for no VAT, so nothing is added to them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../features/money/domain/service_item.dart';
import '../../../features/money/domain/space_rental.dart';
import '../../../features/sessions/providers/session_providers.dart';
import '../../settings/setting_defaults.g.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../data/demo_money.dart';
import '../demo_space_ids.dart';
import 'demo_session_seed.dart';

/// What the studio's rooms cost an hour, in pence.
const demoTreatmentRoomHourly = 1800, demoStudioARoomHourly = 3000;

const _emilsId = 'demo-studio-emil';
const _treatmentHired = 'demo-room-hired-treatment', _studioHired = 'demo-room-hired-studio';
const _invoiceNumber = 'SB-2026-0001';

/// The service of the studio's catalogue a hired room is invoiced as.
const demoBrightonRoomHire = ServiceItem(
  id: 'demo-studio-room-hire',
  workspaceId: demoStudioSpaceId,
  name: 'Room hire',
  priceCents: 0,
  active: true,
);

/// The studio's rate cards: one price an hour for each room it hires out.
final demoStudioRates = <PriceRuleLine>[
  for (final (room, price) in const [
    (demoTreatmentRoomId, demoTreatmentRoomHourly),
    (demoStudioARoomId, demoStudioARoomHourly),
  ])
    PriceRuleLine(
      id: 'demo-rate-$room',
      place: (kind: RentalPlaceKind.sessionRoom, id: room),
      unit: PriceUnit.hour,
      priceMinor: price,
    ),
];

/// The terms a Demo business hires its rooms out on, in its [currency] and on the clock of [zone]: the product's own
/// settings.
RoomHireRules demoHireRules(String currency, String zone) => (
  currency: currency,
  lateSharePercent: SettingDefaults.sessionsRoomHireLateShare,
  cancelHours: SettingDefaults.sessionsRoomReserveCancelHours,
  location: workspaceLocationOf(zone),
  hasService: true,
);

/// The first Saturday of last month, and the one after it, seen on the day of [now].
({DateTime first, DateTime second}) _hiredDays(DateTime now) {
  final start = DateTime(now.year, now.month - 1);
  final first = DateTime(start.year, start.month, 1 + (DateTime.saturday - start.weekday) % DateTime.daysPerWeek);
  return (first: first, second: DateTime(first.year, first.month, first.day + DateTime.daysPerWeek));
}

DateTime _at(DateTime day, int hour) =>
    tz.TZDateTime(workspaceLocationOf(demoStudioZone), day.year, day.month, day.day, hour).toUtc();

/// The rooms Emil hired last month, seen on the day of [now].
List<KeptRoomReservation> demoStudioHiredRooms(DateTime now) {
  final days = _hiredDays(now);
  KeptRoomReservation hired(String id, String room, DateTime day, int from, int until, {required bool byStudio}) => (
    workspaceId: demoStudioSpaceId,
    roomId: room,
    details: RoomHoldDetails(
      reservationId: id,
      state: RoomReservationState.reserved,
      purpose: RoomPurpose.ownWork,
      startsAt: _at(day, from),
      endsAt: _at(day, until),
      practitionerId: _emilsId,
      practitioner: 'Emil Brandt',
      madeBy: byStudio ? const RoomActor(name: 'Ada', business: true) : const RoomActor(name: 'Emil Brandt', business: false),
    ),
  );
  return [
    hired(_treatmentHired, demoTreatmentRoomId, days.first, 9, 12, byStudio: false),
    hired(_studioHired, demoStudioARoomId, days.second, 10, 12, byStudio: true),
  ];
}

/// The prices kept with the studio's reservations and what is charged for those that are over, on the day of [now]; Emil
/// is invoiced as the member he is there.
RoomHireStore demoStudioHire(DateTime now) {
  final days = _hiredDays(now);
  final saturday = demoStudioMovedSaturday(DateTime(now.year, now.month, now.day));
  RoomHireTerms hourly(int units, int price, DateTime starts, {bool byStudio = false}) => RoomHireTerms(
    unit: PriceUnit.hour,
    mode: PriceLineMode.perUnit,
    units: units,
    unitPriceMinor: price,
    amountMinor: units * price,
    currency: 'GBP',
    // what the studio set itself is cancelled free until it starts
    cancelUntil: byStudio ? starts : starts.subtract(const Duration(hours: SettingDefaults.sessionsRoomReserveCancelHours)),
    lateSharePercent: SettingDefaults.sessionsRoomHireLateShare,
  );
  final store = RoomHireStore(customers: {_emilsId: demoStudioEmilMemberId})
    ..prices.addAll({
      _treatmentHired: [hourly(3, demoTreatmentRoomHourly, _at(days.first, 9))],
      _studioHired: [hourly(2, demoStudioARoomHourly, _at(days.second, 10), byStudio: true)],
      'demo-room-reservation-emil': [hourly(3, demoTreatmentRoomHourly, _at(saturday, 9))],
    });
  for (final id in const [_treatmentHired, _studioHired]) {
    store.charges[id] = RoomHireCharge(
      late: false,
      amountMinor: store.prices[id]!.single.amountMinor,
      currency: 'GBP',
      invoiceNumber: _invoiceNumber,
    );
  }
  return store;
}

/// The invoice of last month's rooms, one line for each, issued on the first of this month.
void seedStudioRoomHire(DemoMoney money, DateTime today) {
  final hire = demoStudioHire(today);
  final lines = [
    for (final (id, room) in const [(_treatmentHired, 'Treatment room'), (_studioHired, 'Studio A')])
      InvoiceLine(label: '${demoBrightonRoomHire.name}: $room', amountCents: hire.prices[id]!.single.amountMinor),
  ];
  money.invoices.add(
    Invoice(
      id: 'demo-studio-room-hire-invoice',
      workspaceId: demoStudioSpaceId,
      memberId: demoStudioEmilMemberId,
      number: _invoiceNumber,
      issuedAt: DateTime(today.year, today.month),
      title: demoBrightonRoomHire.name,
      lines: lines,
      totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
      currency: 'GBP',
      memberName: 'Emil Brandt',
      memberAddress: '',
      workspaceName: 'Studio Brighton',
      workspaceAddress: '12 Kensington Gardens, BN1 4AL Brighton',
      issuerName: 'Ada',
      signature: 'e' * 64,
      keepsOriginal: true,
    ),
  );
}
