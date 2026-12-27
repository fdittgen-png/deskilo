// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a document can be made out to, sorted for its customer field: the
// billing customers first, then the members, and whoever is already on the
// document even when no new document would offer them. Pure Dart.
import '../../../core/text/collation.dart';
import 'billing_customer.dart';

/// One entry of the customer field, as it may be shown: the subject billed, the name it goes by ('' while it has none)
/// and its town, which tells two of the same name apart. It carries no record, so a list cannot show more than this.
class DocumentCustomer {
  const DocumentCustomer({required this.id, required this.name, this.town = '', this.wasMember});

  final String id;
  final String name;
  final String town;

  /// Until when somebody who left was a member; null for anybody else.
  final ({DateTime? until})? wasMember;
}

/// The entries of a document's customer field.
class DocumentCustomers {
  const DocumentCustomers._({required this.customers, required this.members, required this.chosen, required this.chosenParty});

  /// Sorts [parties] and the members of [names] for a document made out to [chosen]. An archived or one-time customer
  /// is offered for nothing new, nor is a member of [notBillable]; [shownOf] is the name and the town a billing record
  /// is shown under.
  factory DocumentCustomers.of({
    required List<BillingParty> parties,
    required Map<String, String> names,
    required Set<String> notBillable,
    required String? chosen,
    required ({String name, String town}) Function(BillingParty party) shownOf,
  }) {
    final byId = {for (final p in parties) p.subjectId: p};
    DocumentCustomer entry(BillingParty p) {
      final (:name, :town) = shownOf(p);
      return DocumentCustomer(
        id: p.subjectId,
        name: p.isCustomer ? name : _firstWord(names[p.subjectId], name),
        town: town.trim(),
        wasMember: p.wasMember,
      );
    }

    final own = byId[chosen];
    final people = [
      for (final MapEntry(:key, :value) in names.entries)
        if (!byId.containsKey(key) && !notBillable.contains(key)) DocumentCustomer(id: key, name: value.trim()),
    ];
    final billed = parties.where((p) => !p.archived && !p.oneTime);
    return DocumentCustomers._(
      customers: billed.where((p) => p.isCustomer).map(entry).toList()..sort(_byName),
      members: [...billed.where((p) => !p.isCustomer).map(entry), ...people]..sort(_byName),
      chosen: chosen == null
          ? null
          : own != null
          ? entry(own)
          : DocumentCustomer(id: chosen, name: (names[chosen] ?? '').trim()),
      chosenParty: own,
    );
  }

  final List<DocumentCustomer> customers;
  final List<DocumentCustomer> members;

  /// Whom the document is made out to, offered or not; null while nobody is.
  final DocumentCustomer? chosen;

  /// The billing record of [chosen], for the page that shows or opens it; null for whoever has none.
  final BillingParty? chosenParty;

  int get length => customers.length + members.length;

  /// The first of [name] and [other] that says something.
  static String _firstWord(String? name, String other) => (name ?? '').trim().isEmpty ? other : name!.trim();

  /// By name, those without one last.
  static int _byName(DocumentCustomer a, DocumentCustomer b) {
    if (a.name.isEmpty != b.name.isEmpty) return a.name.isEmpty ? 1 : -1;
    return compareNames(a.name, b.name);
  }
}
