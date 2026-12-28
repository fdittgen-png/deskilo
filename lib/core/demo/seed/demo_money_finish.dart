// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3601 -- the last steps of the Demo's money, in one place: the year of
// invoices, their VAT, the register's order and the plan prices the live
// statement charges; the studio's class before the VAT (#3631).
import '../data/demo_money.dart';
import 'demo_goods_abroad_seed.dart' show seedDemoGoodsAbroadInvoice;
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
/// register's order, the plan prices the live statement charges (#3601) and
/// the invoice for goods sold abroad.
void finishDemoMoney(DemoMoney money, DateTime now) {
  seedDemoYearOfMoney(money, now);
  for (final offered in [demoStudioClass, ...demoStudioClasses]) {
    if (!money.services.any((s) => s.id == offered.id)) money.services.add(offered);
  }
  if (!money.services.any((s) => s.id == demoStudioMassageId)) money.services.add(demoStudioMassage); // #3637
  for (final pass in [...demoStudioPasses, ...demoCoworkingPasses]) { // #4578, #4718 P4
    if (!money.services.any((s) => s.id == pass.id)) money.services.add(pass);
  }
  applyDemoVat(money);
  _orderDemoRegister(money);
  alignDemoBandsWithPlans(money, now);
  // after the VAT of the other invoices: this one has none, and says why
  seedDemoGoodsAbroadInvoice(money, now);
}
