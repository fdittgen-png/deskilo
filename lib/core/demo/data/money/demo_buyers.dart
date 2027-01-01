// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3674 — what a session knows of its customers beyond the business's month:
// a customer's own month, what their details leave missing for an invoice,
// and the buyer an issued invoice names. Empty in a test fake; the Demo sets
// them (demo_newcomers_seed.dart). #4833 -- and the business an issued
// document comes from, with the person who issued it (demo_issuing.dart).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../features/money/domain/statement.dart';
import 'demo_issuing.dart' show DemoSeller;

class DemoBuyers {
  /// A customer's own month where it is not the business's (a newcomer
  /// without the subscription), keyed `member|period`.
  final months = <String, Statement>{};

  /// What the customer's own details leave missing, as the server reads the
  /// buyer; null: nothing beyond the session's own missing essentials.
  List<String> Function(String memberId)? missing;

  /// The buyer an issued invoice names, as the server snapshots it; null:
  /// the distinguishable placeholders the archive tests read (a test fake
  /// only: every Demo space names its buyers, #4833).
  ({String name, String address}) Function(String memberId)? of;

  /// The buyer a customer on the business's own list of customers is, by the name and the address of that record; null
  /// for anybody who has none.
  ({String name, String address})? Function(String subjectId)? customer;

  /// Who an invoice of [subjectId] is made out to: the customer the business bills, else the member; null in a test fake
  /// that names nobody.
  ({String name, String address})? named(String subjectId) => customer?.call(subjectId) ?? of?.call(subjectId);

  /// #4833 -- the business an issued document comes from and the person who
  /// issued it, read at issue; null: the test fake's own space and member.
  DemoSeller Function()? seller;

  /// #4105 -- the parties an issue to [memberId] would store, as the server's
  /// draft answers them; null: the session says nothing about a channel.
  ({InvoiceParty seller, InvoiceParty buyer}) Function(String memberId)? parties;
}
