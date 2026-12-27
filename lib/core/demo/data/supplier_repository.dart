// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/supplier_saved_values.dart';
import '../../codes/dk_code.dart';
import '../../failure/saved_as_seen.dart';
import '../demo_table.dart';


/// #2567 — suppliers in memory. The server verifies an identifier against
/// its jurisdiction's pattern; the demo only checks the prefix-and-body
/// shape, which is enough to show a merge key and a number sequence.
class FakeSupplierRepository implements SupplierRepository {
  final suppliers = DemoTable<Supplier>((s) => s.id);
  final reviews = DemoTable<SupplierReview>((r) => r.id);
  final Map<String, List<SupplierBankRevision>> bank = {};

  /// The suppliers that are a member or a billing customer of the business: supplier id to member or customer id. The
  /// Demo's person of either is that member or customer itself.
  final Map<String, String> partyMembers = {};

  /// Who changed which value of a supplier, by its id.
  final Map<String, ChangeNotes> notes = {};

  static String _personOf(String memberId) => 'demo-person-$memberId';

  static String _canonical(String raw) {
    final v = raw.toUpperCase().replaceAll(RegExp(r'[ .\-]'), '');
    return RegExp(r'^[A-Z]{2}[A-Z0-9]+$').hasMatch(v) ? v : '';
  }

  String _nextNumber() {
    var max = 0;
    for (final s in suppliers) {
      final n = int.tryParse(s.number);
      if (n != null && n > max) max = n;
    }
    return '${max + 1}';
  }

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async =>
      List.unmodifiable(suppliers);

  @override
  Future<List<SupplierReview>> fetchReviews(String workspaceId) async =>
      List.unmodifiable(reviews);

  @override
  Future<List<SupplierBankRevision>> fetchBankHistory(
    String workspaceId,
    String supplierId,
  ) async => List.unmodifiable(bank[supplierId] ?? const []);

  @override
  Future<String> save(String workspaceId, SupplierDraft entered) async {
    final draft = _overNow(entered);
    final canonical = _canonical(draft.taxId);
    if (canonical.isNotEmpty &&
        draft.taxIdKind == SupplierIdKind.vat &&
        suppliers.any(
          (s) =>
              s.id != draft.id &&
              s.taxIdKind == SupplierIdKind.vat &&
              s.taxIdentifier == canonical,
        )) {
      throw StateError('another supplier already has this tax identifier');
    }
    final number = draft.number.trim();
    if (number.isNotEmpty &&
        suppliers.any((s) => s.id != draft.id && s.number == number)) {
      throw StateError('this supplier number is already used');
    }
    final i = suppliers.indexOfId(draft.id);
    final id = draft.id ?? suppliers.nextId('supplier');
    final next = Supplier(
      id: id,
      number: number.isNotEmpty
          ? number
          : (i >= 0 ? suppliers[i].number : _nextNumber()),
      name: draft.name.trim(),
      taxIdEntered: draft.taxId.trim(),
      taxIdentifier: canonical,
      taxIdKind: draft.taxIdKind,
      street: draft.street,
      postalCode: draft.postalCode,
      city: draft.city,
      countryCode: draft.countryCode.toUpperCase(),
      subdivision: draft.subdivision,
      contact: draft.contact,
      status: i >= 0 ? suppliers[i].status : SupplierStatus.active,
      bankRevision: i >= 0 ? suppliers[i].bankRevision : 0,
    );
    suppliers.upsert(next);
    return id;
  }

  /// [draft] with what it changes over what is stored now; refused where one of its values moved since the form showed it.
  SupplierDraft _overNow(SupplierDraft draft) {
    final held = suppliers.where((s) => s.id == draft.id).firstOrNull;
    if (held == null || draft.seen == null) return draft;
    final changes = supplierChanges(draft);
    final now = SupplierDraft.of(held);
    changes.refuseMoved(
      supplierSavedValues(now),
      compared: supplierValueCompared,
      groups: supplierValueGroups,
      notes: notes[held.id] ?? const {},
    );
    return supplierDraftWith(now, changes.changed);
  }

  Supplier _by(String id) => suppliers.firstWhere((s) => s.id == id);

  void _replace(Supplier s, {SupplierStatus? status, int? bankRevision}) {
    final i = suppliers.indexOfId(s.id);
    suppliers[i] = Supplier(
      id: s.id,
      number: s.number,
      name: s.name,
      taxIdEntered: s.taxIdEntered,
      taxIdentifier: s.taxIdentifier,
      taxIdKind: s.taxIdKind,
      street: s.street,
      postalCode: s.postalCode,
      city: s.city,
      countryCode: s.countryCode,
      subdivision: s.subdivision,
      contact: s.contact,
      status: status ?? s.status,
      bankRevision: bankRevision ?? s.bankRevision,
    );
  }

  @override
  Future<void> setStatus(String supplierId, SupplierStatus status) async =>
      _replace(_by(supplierId), status: status);

  @override
  Future<int> setBank(
    String supplierId, {
    required String accountHolder,
    required String iban,
    required String bic,
  }) async {
    final s = _by(supplierId);
    final history = bank.putIfAbsent(supplierId, () => []);
    final clean = iban.replaceAll(RegExp(r'\s'), '').toUpperCase();
    final cleared = accountHolder.isEmpty && clean.isEmpty && bic.isEmpty;
    final revision = s.bankRevision + 1;
    history.insert(
      0,
      SupplierBankRevision(
        revision: revision,
        accountHolder: accountHolder,
        iban: clean,
        bic: bic.toUpperCase(),
        validation: cleared
            ? BankValidation.cleared
            : RegExp(r'^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$').hasMatch(clean)
            ? BankValidation.valid
            : BankValidation.invalid,
        detail: '',
        changedAt: '',
      ),
    );
    _replace(s, bankRevision: revision);
    return revision;
  }

  @override
  Future<String> resolveReview(String reviewId, String? supplierId) async {
    final i = reviews.indexOfId(reviewId);
    if (i < 0) throw StateError('unknown review candidate');
    final review = reviews.removeAt(i);
    return supplierId ??
        await save(
          '',
          SupplierDraft(
            name: review.sourceName,
            taxId: review.sourceIdentifier,
          ),
        );
  }

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async => [
    for (final MapEntry(key: supplier, value: member) in partyMembers.entries)
      SupplierPartyMember(supplierId: supplier, personId: _personOf(member), memberId: member),
  ];

  @override
  Future<void> linkToMember(String supplierId, String memberId, {String? expectedPersonId}) async {
    if (suppliers.indexOfId(supplierId) < 0) {
      throw const PostgrestException(message: 'no such supplier', code: DkCode.dku08);
    }
    final current = partyMembers[supplierId];
    if (current == memberId) return;
    if ((current == null ? null : _personOf(current)) != expectedPersonId) {
      throw const PostgrestException(message: 'the supplier\'s link changed meanwhile', code: DkCode.dku09);
    }
    partyMembers[supplierId] = memberId;
  }

  @override
  Future<void> unlinkMember(String supplierId, String expectedPersonId) async {
    final current = partyMembers[supplierId];
    if (current == null) return;
    if (_personOf(current) != expectedPersonId) {
      throw const PostgrestException(message: 'the supplier\'s link changed meanwhile', code: DkCode.dku09);
    }
    partyMembers.remove(supplierId);
  }
}
