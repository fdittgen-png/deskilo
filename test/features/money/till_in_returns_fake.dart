// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A till as the pages of the returns see it, scripted by a test.
import 'package:deskilo/features/money/domain/till_in_returns.dart';
import 'package:deskilo/features/money/domain/till_sales_left_out.dart';

/// A till with two sales that a declared return left out, until they are taken in.
class FakeTill implements TillSalesCounts {
  final FakeTillInReturns inside = FakeTillInReturns();

  @override
  TillSalesLeftOutReader get ofBooks => this;
  @override
  TillSalesLeftOutReader get ofDocuments => this;
  @override
  TillInReturnsReader get inReturns => inside;
  @override
  final FakeTillVatDays byDay = FakeTillVatDays();

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async =>
      inside.taken ? const [] : [(currency: 'EUR', sales: 2, salesMinor: 2400, corrections: 0, correctionsMinor: 0)];
}

/// What the returns hold of that till, as the test sets it.
class FakeTillInReturns implements TillInReturnsReader {
  bool taken = false;
  bool refuses = false;
  bool unreadable = false;
  List<DateTime> ofMonths = const [];
  TillInReturns? held = const TillInReturns(currency: 'EUR');

  @override
  Future<TillInReturns?> read(TillReturnPeriod period) async => unreadable ? throw StateError('no answer') : held;
  @override
  Future<List<DateTime>> months(String workspaceId) async => ofMonths;
  @override
  Future<void> takeIn(String declarationId) async => refuses ? throw StateError('refused') : taken = true;
}

/// The same till day by day, as the test sets it.
class FakeTillVatDays implements TillVatDaysReader {
  bool unreadable = false;
  TillVatDays held = const TillVatDays();
  List<int> ofYears = const [];

  /// The receipts as issued, and the periods they were asked for.
  TillIssued ofReceipts = const TillIssued();
  final List<TillReturnPeriod> asked = [];

  @override
  Future<TillIssued> issued(TillReturnPeriod period) async {
    asked.add(period);
    return unreadable ? throw StateError('no answer') : ofReceipts;
  }

  @override
  Future<TillVatDays> read(TillReturnPeriod period) async => unreadable ? throw StateError('no answer') : held;
  @override
  Future<List<int>> years(String workspaceId) async => unreadable ? throw StateError('no answer') : ofYears;
}
