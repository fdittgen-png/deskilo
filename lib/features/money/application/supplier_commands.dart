// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2567 — the one door for supplier master data. The server decides who may
// (manageBilling, supplyExpenses on) and what is a duplicate; this refuses
// only what cannot be a supplier at all.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/linked_details.dart';
import '../domain/supplier_party_link.dart';
import '../domain/supplier_saved_values.dart';

/// Why the details of a linked business were not taken over in a supplier.
enum TakeDetailsRefusalKind {
  /// Somebody changed the supplier since it was read.
  changed,

  /// Another supplier already carries the tax number.
  taxIdTaken,
}

/// The refusal of [SupplierCommands.takeTheirs], before anything is saved.
class TakeDetailsRefusal implements TypedRefusal {
  const TakeDetailsRefusal(this.kind);

  final TakeDetailsRefusalKind kind;
}

class SupplierCommands {
  const SupplierCommands(this._repository);

  final SupplierRepository _repository;

  /// Saves [draft]; null when it has no name (nothing is sent). One that changes nothing its form showed is saved already. Refused
  /// (ValuesChangedMeanwhile) when somebody else changed one of its values since the form showed it.
  Future<String?> save(String workspaceId, SupplierDraft draft) async {
    if (draft.name.trim().isEmpty) return null;
    if (draft.id case final id? when supplierChanges(draft).isEmpty) return id;
    return _repository.save(workspaceId, draft);
  }

  /// Saves the differences [taken] from the linked business in [seen], through the normal save. [readAgain] reads the suppliers
  /// first: one that changed since [seen] was shown is refused. A detail somebody changes after that reading is refused by the
  /// save itself (ValuesChangedMeanwhile); what they change besides stands next to the details taken over.
  Future<CommandOutcome<void>> takeTheirs(
    String workspaceId,
    Supplier seen,
    List<DetailDifference> taken, {
    required Future<List<Supplier>> Function() readAgain,
  }) => runCommand(
    () async {
      final now = await readAgain();
      final current = now.where((s) => s.id == seen.id).firstOrNull;
      if (current == null || _content(current) != _content(seen)) {
        throw const TakeDetailsRefusal(TakeDetailsRefusalKind.changed);
      }
      final draft = supplierWithTheirs(seen, taken);
      final number = draft.taxId.trim();
      if (number.isNotEmpty &&
          draft.taxIdKind == SupplierIdKind.vat &&
          now.any((s) => s.id != seen.id && s.taxIdKind == SupplierIdKind.vat && sameTaxNumber(s.taxIdEntered, number))) {
        throw const TakeDetailsRefusal(TakeDetailsRefusalKind.taxIdTaken);
      }
      await _repository.save(workspaceId, draft);
    },
    what: 'details of a linked business not taken over',
  );

  /// What a save of [s] would write, to tell whether it is still the one that was shown.
  static Object _content(Supplier s) => (
    s.name, s.number, s.taxIdEntered, s.taxIdKind, s.street, s.postalCode, s.city, s.countryCode, s.subdivision, s.contact, s.status,
  );

  /// #3855 -- links [supplierId] to the member [memberId] as the same person, over the link seen ([expectedPersonId]).
  Future<void> linkToMember(String supplierId, String memberId, {String? expectedPersonId}) =>
      _repository.linkToMember(supplierId, memberId, expectedPersonId: expectedPersonId);

  /// Links the supplier just made, by the id its save answered, to its person: whether it went through and, where the
  /// server refused it, why. Sent again, the same link changes nothing; one to somebody else is never written over.
  Future<({bool linked, SupplierPartyLinkProblem? problem})> linkNew(String supplierId, String memberId) async {
    try {
      await linkToMember(supplierId, memberId);
      return (linked: true, problem: null);
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'money', 'new supplier not linked', error: e, stackTrace: st);
      return (linked: false, problem: supplierPartyLinkProblemOf(refusalCodeOf(e).code));
    }
  }

  /// Unlinks [supplierId] from its person, over the link seen.
  Future<void> unlinkMember(String supplierId, String expectedPersonId) =>
      _repository.unlinkMember(supplierId, expectedPersonId);

  Future<void> archive(String supplierId) =>
      _repository.setStatus(supplierId, SupplierStatus.archived);

  Future<void> restore(String supplierId) =>
      _repository.setStatus(supplierId, SupplierStatus.active);

  /// A bank-detail change; the server records the revision and judges it.
  Future<int> changeBank(
    String supplierId, {
    required String accountHolder,
    required String iban,
    required String bic,
  }) => _repository.setBank(
    supplierId,
    accountHolder: accountHolder.trim(),
    iban: iban.trim(),
    bic: bic.trim(),
  );

  Future<String> resolveReview(String reviewId, String? supplierId) =>
      _repository.resolveReview(reviewId, supplierId);
}
