// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3601 -- the last steps of the Demo's money, in one place: the year of
// invoices, their VAT, the register's order and the plan prices the live
// statement charges; the studio's class before the VAT (#3631).
import '../../../features/money/domain/service_item.dart';
import '../data/demo_money.dart';
import 'demo_money_seed.dart' show alignDemoBandsWithPlans;
import 'demo_year_seed.dart' show applyDemoVat, seedDemoYearOfMoney;

/// #3601 — the register of a month reads with the other members' invoices
/// first: the owner is a paying member and keeps every invoice of her own,
/// but a visitor's first impression of the register is not "the owner billing
/// herself". The seed issues a month's invoices on one day; the members'
/// invoices are issued an hour after the owner's, so the register (newest
/// first) lists them first. No date, amount or figure moves.
void _orderDemoRegister(DemoMoney money, {String owner = 'member-1'}) {
  for (var i = 0; i < money.invoices.length; i++) {
    final invoice = money.invoices[i];
    if (invoice.memberId == owner) continue;
    final day = invoice.issuedAt;
    // Only a day's start: an invoice already given an hour keeps it.
    if (day.hour == 0 && day.minute == 0) {
      money.invoices[i] = invoice.copyWith(
        issuedAt: day.add(const Duration(hours: 1)),
      );
    }
  }
}

/// The last steps of the Demo's money: the year of invoices, their VAT, the
/// register's order and the plan prices the live statement charges (#3601).
void finishDemoMoney(DemoMoney money, DateTime now) {
  seedDemoYearOfMoney(money, now);
  if (!money.services.any((s) => s.id == demoStudioClassId)) money.services.add(demoStudioClass);
  if (!money.services.any((s) => s.id == demoStudioMassageId)) money.services.add(_demoStudioMassage); // #3637
  for (final pass in [...demoStudioPasses, ...demoCoworkingPasses]) { // #4578, #4718 P4
    if (!money.services.any((s) => s.id == pass.id)) money.services.add(pass);
  }
  applyDemoVat(money);
  _orderDemoRegister(money);
  alignDemoBandsWithPlans(money, now);
}

/// #3637 -- the reference business's appointment: a massage of an hour in a cabin, a quarter of an hour kept after it to
/// tidy up, offered every half hour.
const demoStudioMassageId = 'demo-service-massage';

const _demoStudioMassage = ServiceItem(
  id: demoStudioMassageId,
  workspaceId: 'ws-1',
  name: 'Massage',
  priceCents: 6000,
  active: true,
  durationMinutes: 60,
  session: ServiceSessionFacts(
    offeredAs: ServiceOffer.appointment,
    usualCapacity: 1,
    roomKind: 'Cabine',
    delivery: ServiceDelivery.onSite,
    appointment: AppointmentTimes(bufferAfter: 15, step: 30),
  ),
);
