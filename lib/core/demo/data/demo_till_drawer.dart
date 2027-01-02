// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the Demo's cash drawer: the server's rules of the till sessions, in memory. One open session per till; the
// expected cash is the float plus the cash sales and the paid-in, less the refunds and the paid-out; the expected figure is
// refused (DKN01) while a session is open and counted blind, unless the person may see the finances; a count that differs
// is closed with its reason; a request id answers the same act again.
//
// #4718 -- the facade over small units under till/: the pure rules (demo_drawer_rules.dart), what the drawer reads
// from the app (demo_drawer_setup.dart), its state (demo_drawer_store.dart), and one class per concern: the tills
// (demo_drawer_tills.dart), the sessions and the cash (demo_drawer_cash.dart), the business's lists
// (demo_drawer_lists.dart) and the day close (demo_drawer_day.dart). The money domain comes in through the till's door.
import 'demo_till_bills.dart';
import 'demo_tse_signer.dart';
import 'till/demo_drawer_cash.dart';
import 'till/demo_drawer_day.dart';
import 'till/demo_drawer_lists.dart';
import 'till/demo_drawer_setup.dart';
import 'till/demo_drawer_store.dart';
import 'till/demo_drawer_tills.dart';
import 'till/demo_second_person.dart';
import 'till/demo_till_domain.dart';

/// The settings the drawer's rules read, as the business set them.
typedef DrawerRules = DrawerSettings;

class DemoTillDrawer implements TillDrawerPort {
  DemoTillDrawer({List<DrawerTill>? tills, String currency = 'EUR'})
    : _t = DemoDrawerSetup(currency),
      _s = DemoDrawerStore(tills);

  final DemoDrawerSetup _t;
  final DemoDrawerStore _s;
  late final _tills = DemoDrawerTills(_t, _s);
  late final _cash = DemoDrawerCash(_t, _s)..payBill = bills.payAtDrawer;
  late final _lists = DemoDrawerLists(_s);
  late final _day = DemoDrawerDay(_t, _s);

  /// The reports of the closed days, the oldest first.
  List<DayReport> get closedDays => [for (final (_, report) in _s.closes) report];

  /// The numbers of the receipts the close [dayCloseId] holds.
  Set<String> receiptsOf(String dayCloseId) => _s.closeReceipts[dayCloseId] ?? const {};

  /// The numbers of the receipts of every closed day.
  Set<String> get closedReceipts => {for (final numbers in _s.closeReceipts.values) ...numbers};

  /// What the till [tillId] is called; '' for one that is not in the list.
  String nameOfTill(String? tillId) => tillId == null ? '' : _s.till(tillId)?.name ?? '';

  /// #4511 -- the business currency, whose notes and coins the tills count in.
  String get currency => _t.currency;

  /// #4614 -- the TSE of a German business: cash paid in or out is signed first, as a transfer; null elsewhere.
  DemoTseSigner? get tse => _t.tse;
  set tse(DemoTseSigner? signer) => _t.tse = signer;

  /// #4819 -- the Demo's day, which signed cash is stamped with.
  DateTime Function()? get clock => _t.clock;
  set clock(DateTime Function()? read) => _t.clock = read;

  /// #4614 -- what the TSE signed for each entry, by its id.
  Map<String, Map<String, Object?>> get signedEntries => _t.signedEntries;

  /// The business's settings, read when an act needs them; the registry defaults until the app wires the real ones.
  DrawerRules Function() get rules => _t.rules;
  set rules(DrawerRules Function() read) => _t.rules = read;

  /// Whether the signed-in person may see the finances (and so the expected cash of a blind count).
  bool Function() get canSeeFinances => _t.canSeeFinances;
  set canSeeFinances(bool Function() read) => _t.canSeeFinances = read;

  /// Whether the signed-in person may record outgoing payments (a paid-out above the limit).
  bool Function() get canRecordOutgoing => _t.canRecordOutgoing;
  set canRecordOutgoing(bool Function() read) => _t.canRecordOutgoing = read;

  /// The second person this business's till and drawer ask.
  DemoSecondPerson get second => _t.second;

  /// The signed-in member.
  String Function() get me => _t.me;
  set me(String Function() read) => _t.me = read;

  /// The places a till may be given.
  TillSellingPlaces Function() get places => _t.places;
  set places(TillSellingPlaces Function() read) => _t.places = read;

  /// The bills the cash of these drawers paid.
  late final bills = DemoTillBills(_s, currency: currency);

  /// What the closed days of the tills sent to the bank.
  List<({String sessionId, String till, String day, int minor})> sentToBank() => _day.sentToBank();

  /// The card sales and the meal vouchers of the closed days, which reach the bank later.
  List<DemoCardDay> cardSales() => _day.cardSales();

  // ── the tills (till/demo_drawer_tills.dart) ──

  @override
  Future<List<DrawerTill>> tills(String workspaceId) => _tills.tills(workspaceId);

  @override
  Future<TillSellingPlaces> sellingPlaces(String workspaceId) => _tills.sellingPlaces(workspaceId);

  @override
  Future<DrawerTill> saveTill(String workspaceId, {required String requestId, required DrawerTillEdit till}) =>
      _tills.saveTill(workspaceId, requestId: requestId, till: till);

  // ── the sessions and the cash (till/demo_drawer_cash.dart) ──

  /// Whether a session is open on [tillId]: what a sale needs when the sessions are on.
  bool hasOpenSession(String tillId) => _cash.hasOpenSession(tillId);

  /// A cash sale of [amountMinor] made on [tillId]'s open session.
  void recordCashSale(String tillId, int amountMinor, {String number = ''}) =>
      _cash.recordCashSale(tillId, amountMinor, number: number);

  /// #4576 -- a card sale of [amountMinor] made on [tillId]'s open session: in the day's sales, never in the drawer.
  void recordCardSale(String tillId, int amountMinor, {String number = ''}) =>
      _cash.recordCardSale(tillId, amountMinor, number: number);

  /// #4867 -- a sale on [tillId]'s open session: its cash into the drawer, all of it into the day's sales by tender and rate.
  void recordSale(String tillId, {required int grossMinor, required int taxMinor, required num vatPercent,
      required int cashMinor, int voucherMinor = 0, String number = ''}) =>
      _cash.recordSale(tillId, grossMinor: grossMinor, taxMinor: taxMinor, vatPercent: vatPercent, cashMinor: cashMinor,
          voucherMinor: voucherMinor, number: number);

  /// #4867 -- a correction of a sale made on [tillId].
  void recordCorrection(String tillId, int grossMinor, {String number = ''}) =>
      _cash.recordCorrection(tillId, grossMinor, number: number);

  /// #4868 -- money given back on [tillId]: cash leaves the drawer.
  void recordRefund(String tillId, String kind, int amountMinor) => _cash.recordRefund(tillId, kind, amountMinor);

  /// #4373 -- whether [sessionId] is a session still open: an offline sale is sent into it, a closed one takes nothing.
  bool sessionIsOpen(String sessionId) => _cash.sessionIsOpen(sessionId);

  /// #4373 -- an offline sale reaches the session it was made in.
  void recordOfflineSale(String sessionId, {required int cashMinor, required bool accepted, String number = ''}) =>
      _cash.recordOfflineSale(sessionId, cashMinor: cashMinor, accepted: accepted, number: number);

  @override
  Future<DrawerOpened> openSession(String workspaceId, {required String requestId, required String tillId,
      required int floatMinor, Denominations? denominations}) =>
      _cash.openSession(workspaceId, requestId: requestId, tillId: tillId, floatMinor: floatMinor,
          denominations: denominations);

  @override
  Future<DrawerEntryMade> cashEntry(String workspaceId, {required String requestId, required String sessionId,
      required DrawerEntry entry}) =>
      _cash.cashEntry(workspaceId, requestId: requestId, sessionId: sessionId, entry: entry);

  @override
  Future<DrawerCash> expected(String workspaceId, {required String sessionId}) =>
      _cash.expected(workspaceId, sessionId: sessionId);

  @override
  Future<DrawerClosed> closeSession(String workspaceId, {required String requestId, required String sessionId,
      required DrawerCount count, String? approvalId}) =>
      _cash.closeSession(workspaceId, requestId: requestId, sessionId: sessionId, count: count, approvalId: approvalId);

  /// #4614 -- the Leipzig till's morning: the front counter opened with its float, and change paid in, signed by its TSE.
  Future<void> seedSignedFloat(String workspaceId) => _cash.seedSignedFloat(workspaceId);

  /// #4367 -- a session opened on [tillId] with [floatMinor] for the Demo's seed, as an open keeps it; its id.
  String seedSession(String tillId, int floatMinor) => _cash.seedSession(tillId, floatMinor);

  // ── the business's lists (till/demo_drawer_lists.dart) ──

  @override
  Future<List<TillCategory>> tillCategories(String workspaceId) => _lists.tillCategories(workspaceId);

  @override
  Future<TillCategory> saveTillCategory(String workspaceId, {String? code, required String name, int? position,
      bool? archived}) =>
      _lists.saveTillCategory(workspaceId, code: code, name: name, position: position, archived: archived);

  @override
  Future<List<CashReason>> cashReasons(String workspaceId) => _lists.cashReasons(workspaceId);

  @override
  Future<CashReason> saveCashReason(String workspaceId, {String? code, required String name,
      required Set<CashReasonProcess> processes, int? position, bool? archived}) =>
      _lists.saveCashReason(workspaceId, code: code, name: name, processes: processes, position: position,
          archived: archived);

  // ── the day close (till/demo_drawer_day.dart) ──

  @override
  Future<List<DayCloseRow>> dayCloses(String workspaceId) => _day.dayCloses(workspaceId);

  @override
  Future<DayReport> closeDay(String workspaceId, {required String requestId, String? siteId,
      required String businessDate}) =>
      _day.closeDay(workspaceId, requestId: requestId, siteId: siteId, businessDate: businessDate);

  /// #4367 -- the Demo's closed day, as the server keeps one (demo_drawer_day.dart).
  void seedClosedDay(
    String sessionId, {
    ({int minor, String purchaseId})? paidOut,
    required int countedMinor,
    ({String code, String name})? reason,
    required String businessDate,
    bool decidedAlone = false,
  }) =>
      _day.seedClosedDay(sessionId, paidOut: paidOut, countedMinor: countedMinor, reason: reason,
          businessDate: businessDate, decidedAlone: decidedAlone);

  @override
  Future<DayReport> dayReport(String workspaceId, {required String dayCloseId}) =>
      _day.dayReport(workspaceId, dayCloseId: dayCloseId);
}
