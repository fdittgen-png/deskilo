// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The contacts of a business's customers kept in memory (the Demo's and the
// tests'), under the rules the server applies: a contact has a name of 1 to 120
// characters and an e-mail that is an address or nothing; one contact per
// customer is the preferred one; a retired contact is no longer preferred and
// no longer suggested; an erased one is gone. A refusal carries the server's
// code and field, so the commands word it as they word the server's.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/text/collation.dart';
import '../domain/customer_contact.dart';

/// The contacts of the customers, in memory.
class InMemoryCustomerContacts implements CustomerContactRepository {
  InMemoryCustomerContacts();

  final Map<String, List<CustomerContact>> _contacts = {};
  final Map<String, List<String>> _cards = {};
  int _next = 0;

  static final _email = RegExp(r'^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$');

  List<CustomerContact> _of(String workspaceId) => _contacts.putIfAbsent(workspaceId, () => []);

  PostgrestException _refused(String field) =>
      PostgrestException(message: 'customer contact: $field', code: DkCode.dkq06, details: field);

  /// The persons the published card of the business [subjectId] is linked to shows, as the server would suggest them
  /// after the customer's contacts.
  void seedCard(String workspaceId, String subjectId, List<String> names) => _cards['$workspaceId|$subjectId'] = names;

  @override
  Future<List<CustomerContact>> contacts(String workspaceId, String subjectId) async => [
    for (final c in _of(workspaceId))
      if (c.subjectId == subjectId) c,
  ]..sort(_inUseFirst);

  /// The ones in use first, the preferred one first among them, then by name: the server's order.
  static int _inUseFirst(CustomerContact a, CustomerContact b) {
    if (a.retired != b.retired) return a.retired ? 1 : -1;
    if (a.preferred != b.preferred) return a.preferred ? -1 : 1;
    return compareNames(a.name, b.name);
  }

  @override
  Future<CustomerContact> save(String workspaceId, CustomerContactDraft draft, {required String requestId}) async {
    final all = _of(workspaceId);
    final at = draft.id == null ? -1 : all.indexWhere((c) => c.id == draft.id);
    if (draft.id != null && at < 0) throw _refused('contact_id');
    final held = at < 0 ? null : all[at];
    _check(draft, held);
    final name = draft.name.trim();
    final email = draft.email.trim();
    final subject = held?.subjectId ?? draft.subjectId;
    if (draft.preferred) {
      for (final (i, c) in all.indexed) {
        if (c.subjectId == subject && c.preferred && c.id != held?.id) all[i] = _with(c, preferred: false);
      }
    }
    final saved = CustomerContact(
      id: held?.id ?? '$workspaceId-contact-${_next++}',
      subjectId: subject,
      name: name,
      function: draft.function.trim(),
      email: email,
      phone: draft.phone.trim(),
      note: draft.note.trim(),
      preferred: draft.preferred,
      retired: held?.retired ?? false,
      revision: (held?.revision ?? 0) + 1,
    );
    if (held == null) {
      all.add(saved);
    } else {
      all[at] = saved;
    }
    return saved;
  }

  /// Refuses [draft] as the server would: a stale revision of [held], a name, e-mail or function out of bounds, or a
  /// retired contact made the preferred one.
  void _check(CustomerContactDraft draft, CustomerContact? held) {
    if (held != null && draft.revision != null && draft.revision != held.revision) {
      throw const PostgrestException(message: 'customer contact: stale', code: DkCode.dkq02);
    }
    final name = draft.name.trim();
    final email = draft.email.trim();
    if (name.isEmpty || name.length > 120) throw _refused('name');
    if (email.isNotEmpty && !_email.hasMatch(email)) throw _refused('email');
    if (draft.function.trim().length > 60) throw _refused('function');
    if (draft.preferred && (held?.retired ?? false)) throw _refused('preferred');
  }

  /// [c] with [preferred] and [retired] as given, at its next revision.
  static CustomerContact _with(CustomerContact c, {bool? preferred, bool? retired}) => CustomerContact(
    id: c.id,
    subjectId: c.subjectId,
    name: c.name,
    function: c.function,
    email: c.email,
    phone: c.phone,
    note: c.note,
    preferred: preferred ?? c.preferred,
    retired: retired ?? c.retired,
    revision: c.revision + 1,
  );

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _of(workspaceId);
    final at = all.indexWhere((c) => c.id == id);
    if (at < 0) throw _refused('contact_id');
    final c = all[at];
    all[at] = _with(c, retired: retired, preferred: !retired && c.preferred);
  }

  @override
  Future<void> erase(String workspaceId, String id, {required String requestId}) async {
    final all = _of(workspaceId);
    final before = all.length;
    all.removeWhere((c) => c.id == id);
    if (all.length == before) throw _refused('contact_id');
  }

  @override
  Future<List<OrderContactSuggestion>> suggestions(String workspaceId, String subjectId) async => [
    for (final c in await contacts(workspaceId, subjectId))
      if (!c.retired)
        OrderContactSuggestion(
          source: OrderContactSource.contact,
          contactId: c.id,
          name: c.name,
          function: c.function,
          email: c.email,
          phone: c.phone,
          preferred: c.preferred,
        ),
    for (final name in _cards['$workspaceId|$subjectId'] ?? const <String>[])
      OrderContactSuggestion(source: OrderContactSource.card, name: name),
  ];
}
