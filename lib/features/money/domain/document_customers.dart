// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a document can be made out to, sorted for its customer field: the
// billing customers first, then the members, and whoever is already on the
// document even when no new document would offer them. Pure Dart.
import '../../../core/text/collation.dart';
import 'billing_customer.dart';

/// One entry of the customer field: the subject billed, the name it goes by ('' while it has none) and, for whoever
/// has one, the billing record.
class DocumentCustomer {
  const DocumentCustomer({required this.id, required this.name, this.party});

  final String id;
  final String name;
  final BillingParty? party;
}

/// The entries of a document's customer field.
class DocumentCustomers {
  const DocumentCustomers._({required this.customers, required this.members, required this.chosen});

  /// Sorts [parties] and the members of [names] for a document made out to [chosen]. An archived or one-time customer
  /// is offered for nothing new, nor is a member of [notBillable]; [nameOf] is what a billing record is called.
  factory DocumentCustomers.of({
    required List<BillingParty> parties,
    required Map<String, String> names,
    required Set<String> notBillable,
    required String? chosen,
    required String Function(BillingParty party) nameOf,
  }) {
    final byId = {
      for (final p in parties)
        p.subjectId: DocumentCustomer(
          id: p.subjectId,
          name: p.isCustomerOnly ? nameOf(p) : _firstWord(names[p.subjectId], nameOf(p)),
          party: p,
        ),
    };
    final people = [
      for (final MapEntry(:key, :value) in names.entries)
        if (!byId.containsKey(key) && !notBillable.contains(key)) DocumentCustomer(id: key, name: value.trim()),
    ];
    bool offered(DocumentCustomer c) => !c.party!.archived && !c.party!.oneTime;
    final billed = byId.values.where(offered);
    return DocumentCustomers._(
      customers: billed.where((c) => c.party!.isCustomerOnly).toList()..sort(_byName),
      members: [...billed.where((c) => !c.party!.isCustomerOnly), ...people]..sort(_byName),
      chosen: chosen == null
          ? null
          : byId[chosen] ?? DocumentCustomer(id: chosen, name: (names[chosen] ?? '').trim()),
    );
  }

  final List<DocumentCustomer> customers;
  final List<DocumentCustomer> members;

  /// Whom the document is made out to, offered or not; null while nobody is.
  final DocumentCustomer? chosen;

  int get length => customers.length + members.length;

  /// The first of [name] and [other] that says something.
  static String _firstWord(String? name, String other) => (name ?? '').trim().isEmpty ? other : name!.trim();

  /// By name, those without one last.
  static int _byName(DocumentCustomer a, DocumentCustomer b) {
    if (a.name.isEmpty != b.name.isEmpty) return a.name.isEmpty ? 1 : -1;
    return compareNames(a.name, b.name);
  }
}
