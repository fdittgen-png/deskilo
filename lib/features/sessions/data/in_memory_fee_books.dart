// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the fees kept in memory ask of the business they are about: the sessions given, the engagements, the suppliers and the
// bills. The Demo answers from its own seed; a test from lists.
import '../domain/practitioner_engagements.dart';
import '../domain/session_fee_statements.dart';
import '../domain/session_fee_worth.dart';

/// Where a session given stands.
enum GivenSessionState {
  completed,

  /// Over, with its attendance still open.
  notClosed,
  calledOff,
}

/// A session a teacher gave, or was to give.
class GivenSession {
  const GivenSession({
    required this.id,
    required this.practitionerId,
    required this.serviceId,
    required this.startsAt,
    required this.minutes,
    this.engagementId,
    this.state = GivenSessionState.completed,
    this.booked = 0,
    this.attended = 0,
    this.noShows = 0,
    this.lateCancelled = 0,
    this.revision = 1,
  });

  final String id;
  final String practitionerId;

  /// The engagement it was given under; null while nobody said.
  final String? engagementId;
  final String serviceId;

  /// Its start, where the business is.
  final DateTime startsAt;
  final int minutes;
  final GivenSessionState state;
  final int booked;
  final int attended;
  final int noShows;
  final int lateCancelled;
  final int revision;

  /// The day it starts on: it decides the month and the rule.
  DateTime get day => DateTime(startsAt.year, startsAt.month, startsAt.day);
}

/// The bills the fees are owed by, as the purchases keep them.
abstract interface class FeeBills {
  /// The bill [purchaseId]; null when there is none.
  Future<SessionFeeBill?> bill(String purchaseId);

  /// The supplier the bill is of.
  Future<String?> supplierOf(String purchaseId);

  /// Whether the bill states input tax.
  Future<bool> statesTax(String purchaseId);

  /// Makes a bill that waits for approval, for the month that starts on [from], and answers its id.
  Future<String> make({
    required String supplierId,
    required int grossMinor,
    required String currency,
    required DateTime from,
  });

  /// Withdraws a bill nobody approved, so that nothing is owed by it.
  Future<void> withdraw(String purchaseId);

  /// What was credited and what was paid of the approved bill, or null when it is not owed to anybody.
  Future<({int creditedMinor, int paidMinor})?> settled(String purchaseId);

  /// Refuses, before anything is written, when the approved bill may not give way to [invoiceId] by the person acting: for an
  /// invoice of their own somebody else decides.
  Future<void> requireGivingWay(String purchaseId, {required String invoiceId});

  /// Turns the approved bill round in favour of [invoiceId], so that nothing is owed by it.
  Future<void> giveWay(String purchaseId, {required String invoiceId});
}

/// Bills kept in a map.
class InMemoryFeeBills implements FeeBills {
  /// The bills by id, with their supplier; [taxed] names those that state input tax.
  InMemoryFeeBills({Map<String, ({String supplierId, SessionFeeBill bill})> bills = const {}, this.taxed = const {}})
    : _bills = {...bills};

  final Map<String, ({String supplierId, SessionFeeBill bill})> _bills;
  final Set<String> taxed;

  /// Moves [purchaseId] to [state], or edits its amount, as somebody does on the purchases page.
  void change(String purchaseId, {String? state, int? grossMinor}) {
    final held = _bills[purchaseId]!;
    _bills[purchaseId] = (
      supplierId: held.supplierId,
      bill: SessionFeeBill(
        purchaseId: purchaseId,
        state: state ?? held.bill.state,
        currency: held.bill.currency,
        grossMinor: grossMinor ?? held.bill.grossMinor,
        reference: held.bill.reference,
        date: held.bill.date,
      ),
    );
  }

  @override
  Future<SessionFeeBill?> bill(String purchaseId) async => _bills[purchaseId]?.bill;

  @override
  Future<String?> supplierOf(String purchaseId) async => _bills[purchaseId]?.supplierId;

  @override
  Future<bool> statesTax(String purchaseId) async => taxed.contains(purchaseId);

  @override
  Future<String> make({
    required String supplierId,
    required int grossMinor,
    required String currency,
    required DateTime from,
  }) async {
    final id = 'fee-bill-${_bills.length}';
    _bills[id] = (
      supplierId: supplierId,
      bill: SessionFeeBill(purchaseId: id, state: 'pending', currency: currency, grossMinor: grossMinor),
    );
    return id;
  }

  @override
  Future<void> withdraw(String purchaseId) async => change(purchaseId, state: 'cancelled');

  /// What was credited and paid of a bill, as a test says it; a bill that is not named has nothing of either.
  final Map<String, ({int creditedMinor, int paidMinor})> settlements = {};

  /// The invoice each bill gave way to.
  final Map<String, String> gaveWay = {};

  @override
  Future<({int creditedMinor, int paidMinor})?> settled(String purchaseId) async =>
      settlements[purchaseId] ?? (creditedMinor: 0, paidMinor: 0);

  @override
  Future<void> requireGivingWay(String purchaseId, {required String invoiceId}) async {}

  @override
  Future<void> giveWay(String purchaseId, {required String invoiceId}) async => gaveWay[purchaseId] = invoiceId;
}

/// The business the fees kept in memory are about.
class FeeBooks {
  const FeeBooks({
    required this.currency,
    required this.today,
    required this.sessions,
    required this.engagements,
    required this.suppliers,
    required this.practitionerNames,
    required this.serviceNames,
    required this.bills,
    this.generates = _always,
    this.hasVatNumber = _never,
    this.approvesExpenses = _always,
    this.myPractitionerIds = _nobody,
    this.worthOf = _worthNothing,
  });

  static bool _always() => true;
  static bool _never(String supplierId) => false;
  static Set<String> _nobody() => const {};
  static FeeWorth _worthNothing(String sessionId) => (minor: 0, missing: const []);

  final String currency;
  final DateTime Function() today;

  /// Every session that is over or was called off.
  final List<GivenSession> Function() sessions;
  final List<PractitionerEngagement> Function() engagements;

  /// The suppliers of the business; their teachers are read from the [engagements].
  final List<FeeSupplier> Function() suppliers;
  final Map<String, String> practitionerNames;
  final Map<String, String> serviceNames;
  final FeeBills bills;

  /// Whether a confirmed statement makes a bill (the setting), or the invoice is awaited.
  final bool Function() generates;

  /// Whether the supplier with this id has a VAT number.
  final bool Function(String supplierId) hasVatNumber;

  /// Whether the signed-in person may approve expenses, which withdrawing an approved bill asks for.
  final bool Function() approvesExpenses;

  /// The practitioners the signed-in person is.
  final Set<String> Function() myPractitionerIds;

  /// What the session with this id was worth in the books' currency; asked for fees by share alone.
  final FeeWorth Function(String sessionId) worthOf;

  /// The supplier [id] of the business; null when it has none.
  FeeSupplier? supplierNamed(String id) => suppliers().where((s) => s.id == id).firstOrNull;

  /// The practitioners [supplierId] sends.
  Set<String> teachersOf(String supplierId) => {
    for (final e in engagements())
      if (e.supplierId == supplierId) e.practitionerId,
  };

  /// The suppliers that send a teacher, each with the names of its teachers.
  List<FeeSupplier> suppliersWithTeachers() => [
    for (final s in suppliers())
      if (teachersOf(s.id) case final teachers when teachers.isNotEmpty)
        FeeSupplier(
          id: s.id,
          name: s.name,
          active: s.active,
          teachers: [for (final t in teachers) practitionerNames[t] ?? '']..sort(),
        ),
  ];
}
