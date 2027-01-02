// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- the Demo drawer's state: a session and its entries, and the store of everything the drawer remembers (the
// tills, the sessions, the request ids answered, the day closes, the business's cash reasons and till categories).
import '../../../codes/dk_code.dart';
import '../../demo_table.dart';
import 'demo_drawer_rules.dart';
import 'demo_second_person.dart';
import 'demo_till_domain.dart';

/// A cash entry of a session: paid in or paid out.
class DemoDrawerEntry {
  DemoDrawerEntry(this.kind, this.amount, {this.purchase, this.id = '', this.day});

  final String id;

  /// The day the money left the drawer, as far as the entry pays a bill.
  final DateTime? day;

  /// The payments of the bill this money is.
  final Set<String> payments = {};

  final String kind;
  final int amount;

  /// #4367 -- the purchase document a paid-out paid, when it names one.
  final String? purchase;
}

/// A session of a till, as the server keeps it.
class DemoDrawerSession {
  DemoDrawerSession(this.id, this.tillId, this.floatMinor, this.openedBy);

  final String id;
  final String tillId;
  final int floatMinor;
  final String openedBy;
  final List<DemoDrawerEntry> entries = [];
  int cashSales = 0;
  int cashRefunds = 0;

  /// #4576 -- the card sales of the session: not in the drawer, in the day's sales by tender.
  int cardSales = 0;

  /// What meal vouchers paid in the session: not in the drawer, in the day's sales by tender.
  int voucherSales = 0;

  /// #4373 -- the cash of offline sales the server refused: it is in the drawer, so it is in the expected cash.
  int offlineRefused = 0;

  /// #4867 -- the session's sales by tax rate (percent -> gross and tax), its corrections and its refunds by tender,
  /// as the day's report names them.
  final Map<num, ({int gross, int tax})> byRate = {};
  int corrections = 0;
  final Map<String, int> refunds = {};
  bool closed = false;
  bool inDayClose = false;

  /// The business day (`YYYY-MM-DD`) of the day close that holds the session; null before.
  String? businessDate;
  final List<String> receipts = [];
  int counted = 0;
  int banked = 0;
  String reason = '';

  /// The second person who agreed to the difference, or that it was closed alone.
  DemoSecondPersonAnswer second = DemoSecondPerson.nobody;

  /// #4961 -- set when a manager closed it while a device held offline sales of it not sent.
  UnsentAtClose? unsent;

  /// What the entries of [kind] add up to.
  int sum(String kind) =>
      entries.where((e) => e.kind == kind).fold(0, (a, e) => a + e.amount);

  int get expected =>
      floatMinor +
      cashSales -
      cashRefunds +
      offlineRefused +
      sum('paid_in') -
      sum('paid_out');
}

class DemoDrawerStore {
  DemoDrawerStore(List<DrawerTill>? tills)
    : tills = [...(tills ?? demoDrawerTills)];

  final List<DrawerTill> tills;
  final Map<String, DemoDrawerSession> sessions = {};
  final Map<String, Object> answered = {};
  final List<(String, DayReport)> closes = [];

  /// The numbers of the receipts each close holds, by the id of the close.
  final Map<String, Set<String>> closeReceipts = {};
  int _ids = 0;

  /// #4514 (0999) -- the business's cash reasons: the built-in ones, then its own.
  final DemoTable<CashReason> reasons = DemoTable(
    (r) => r.code,
    kBuiltinCashReasons,
  );

  /// #4530 (1019) -- the business's till categories: the ones the Demo's items carry.
  final DemoTable<TillCategory> categories = DemoTable(
    (c) => c.code,
    demoDrawerCategories,
  );

  String id(String prefix) => 'demo-$prefix-${++_ids}';

  /// The answer given to [requestId] before.
  T replayed<T extends Object>(String requestId) => answered[requestId]! as T;

  /// The session open on [tillId], if any.
  DemoDrawerSession? openOn(String tillId) {
    for (final s in sessions.values) {
      if (s.tillId == tillId && !s.closed) return s;
    }
    return null;
  }

  /// [sessionId] while it is open, or the refusal the server gives.
  DemoDrawerSession open(String sessionId) {
    final s = sessions[sessionId];
    if (s == null) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'this session is not open',
        reason: 'session_unknown',
      );
    }
    if (s.closed) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'this session is not open',
        reason: 'closed',
      );
    }
    return s;
  }

  /// Where [tillId] is in the list, or -1.
  int tillAt(String tillId) => tills.indexWhere((t) => t.id == tillId);

  DrawerTill? till(String tillId) =>
      tills.where((t) => t.id == tillId).firstOrNull;
}
