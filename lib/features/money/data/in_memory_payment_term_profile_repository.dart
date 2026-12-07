// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 -- the payment-term profiles kept in memory (the Demo's, and the tests'), under the rules the server applies (1013): a name
// for one that is not built in, an active name kept once (case-folded), a term of 0..365 days, a discount with its days or
// neither, one default and never a retired one, nothing deleted. A member's profile is asked for and written when the request is
// confirmed ([confirm]).
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/payment_term_profile.dart';

class InMemoryPaymentTermProfiles implements PaymentTermProfileRepository {
  InMemoryPaymentTermProfiles({Map<String, List<PaymentTermProfile>>? seed}) {
    if (seed != null) {
      _byWorkspace.addAll({
        for (final e in seed.entries) e.key: [...e.value],
      });
    }
  }

  /// The starter profiles: net 30 days, the default, and 45 days to the end of the month with a 2 % discount within 10 days,
  /// the late penalty and the recovery indemnity a business in France states. #4051 -- [netTen] adds the Demo business's
  /// own default, net 10 days (it bills its members monthly at ten days, as its seeded invoices fall due), and net 30
  /// stays as a second profile.
  factory InMemoryPaymentTermProfiles.starter(String workspaceId, {bool netTen = false}) =>
      InMemoryPaymentTermProfiles(
        seed: {
          workspaceId: [
            if (netTen)
              PaymentTermProfile(
                id: '$workspaceId-terms-net10',
                code: 'p_net10',
                label: 'Net 10',
                sortOrder: 5,
                dueDays: 10,
                isDefault: true,
              ),
            PaymentTermProfile(
              id: '$workspaceId-terms-net30',
              code: 'p_net30',
              label: 'Net 30',
              sortOrder: 10,
              isDefault: !netTen,
            ),
            PaymentTermProfile(
              id: '$workspaceId-terms-45eom',
              code: 'p_45eom',
              label: '45 days end of month',
              sortOrder: 20,
              dueDays: 45,
              endOfMonth: true,
              discountPercent: 2,
              discountDays: 10,
              latePenaltyRate: 12.37,
              recoveryIndemnityMinor: 4000,
            ),
          ],
        },
      );

  final Map<String, List<PaymentTermProfile>> _byWorkspace = {};
  final Map<String, String?> _memberProfiles = {};
  int _next = 0;

  /// The requests made, each pending until [confirm]: (member, profile asked for).
  final List<({String id, String memberId, String? profileId, String reason})>
  requests = [];

  List<PaymentTermProfile> _of(String workspaceId) =>
      _byWorkspace.putIfAbsent(workspaceId, () => []);

  PostgrestException _refused(String detail) => PostgrestException(
    message: 'payment-term profile: $detail',
    code: DkCode.dkx03,
    details: detail,
  );

  @override
  Future<List<PaymentTermProfile>> profiles(String workspaceId) async =>
      [..._of(workspaceId)]..sort(
        (a, b) => a.sortOrder != b.sortOrder
            ? a.sortOrder.compareTo(b.sortOrder)
            : a.code.compareTo(b.code),
      );

  @override
  Future<PaymentTermProfile> save(
    String workspaceId, {
    String? id,
    required PaymentTermProfileDraft draft,
    required String requestId,
  }) async {
    final all = _of(workspaceId);
    final at = id == null ? -1 : all.indexWhere((p) => p.id == id);
    if (id != null && at < 0) throw _refused('profile_unknown');
    final was = at < 0 ? null : all[at];
    final name = draft.label.trim();
    final wrong = paymentTermDraftCheck(draft, builtIn: was?.builtIn ?? false);
    if (wrong.isNotEmpty) throw _refused(_detailOf(wrong.first, name));
    if (draft.isDefault && (was?.retired ?? false)) {
      throw _refused('default_retired');
    }
    if (name.isNotEmpty &&
        all.any(
          (p) =>
              !p.retired &&
              p.id != id &&
              p.label.trim().toLowerCase() == name.toLowerCase(),
        )) {
      throw _refused('label_taken');
    }
    if (draft.isDefault) _clearDefault(all, but: id);
    final made = PaymentTermProfile(
      id: was?.id ?? '$workspaceId-terms-${_next++}',
      code: was?.code ?? 'p_${(_next + 4096).toRadixString(16)}',
      label: name,
      sortOrder: was?.sortOrder ?? 1000,
      builtIn: was?.builtIn ?? false,
      isDefault: draft.isDefault,
      dueDays: draft.dueDays,
      endOfMonth: draft.endOfMonth,
      discountPercent: draft.discountPercent,
      discountDays: draft.discountDays,
      latePenaltyRate: draft.latePenaltyRate,
      recoveryIndemnityMinor: draft.recoveryIndemnityMinor,
      clauses: was?.clauses ?? const {},
    );
    if (at >= 0) {
      all[at] = made;
    } else {
      all.add(made);
    }
    return made;
  }

  @override
  Future<void> setRetired(
    String workspaceId,
    String id, {
    required bool retired,
    required String requestId,
  }) async {
    final all = _of(workspaceId);
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0) throw _refused('profile_unknown');
    final p = all[at];
    if (retired && p.isDefault) throw _refused('default_retired');
    if (!retired &&
        p.retired &&
        p.label.trim().isNotEmpty &&
        all.any(
          (o) =>
              !o.retired &&
              o.id != id &&
              o.label.trim().toLowerCase() == p.label.trim().toLowerCase(),
        )) {
      throw _refused('label_taken');
    }
    all[at] = _with(p, retired: retired);
  }

  @override
  Future<String?> memberProfileId(String workspaceId, String memberId) async =>
      _memberProfiles[memberId];

  @override
  Future<Map<String, String>> memberProfiles(String workspaceId) async => {
    for (final e in _memberProfiles.entries)
      if (e.value != null) e.key: e.value!,
  };

  @override
  Future<String> requestMemberProfile(
    String memberId, {
    required String? profileId,
    String reason = '',
  }) async {
    requests.removeWhere((r) => r.memberId == memberId);
    final id = 'terms-profile-${_next++}';
    requests.add((
      id: id,
      memberId: memberId,
      profileId: profileId,
      reason: reason,
    ));
    return id;
  }

  /// A validator confirms the request [id]: the member is due after the profile it asked for.
  void confirm(String id) {
    final r = requests.firstWhere((r) => r.id == id);
    requests.remove(r);
    _memberProfiles[r.memberId] = r.profileId;
  }

  /// The server's reason for the first wrong part of a draft (1013).
  static String _detailOf(PaymentTermField field, String name) =>
      switch (field) {
        PaymentTermField.name =>
          name.isEmpty ? 'label_required' : 'label_too_long',
        PaymentTermField.dueDays => 'days_invalid',
        PaymentTermField.discount => 'discount_invalid',
        PaymentTermField.penalty => 'penalty_invalid',
      };

  /// No profile of [all] but [but] stays the default.
  static void _clearDefault(
    List<PaymentTermProfile> all, {
    required String? but,
  }) {
    for (final (i, p) in all.indexed) {
      if (p.isDefault && p.id != but) all[i] = _with(p, isDefault: false);
    }
  }

  static PaymentTermProfile _with(
    PaymentTermProfile p, {
    bool? isDefault,
    bool? retired,
  }) => PaymentTermProfile(
    id: p.id,
    code: p.code,
    label: p.label,
    sortOrder: p.sortOrder,
    builtIn: p.builtIn,
    isDefault: isDefault ?? p.isDefault,
    retired: retired ?? p.retired,
    dueDays: p.dueDays,
    endOfMonth: p.endOfMonth,
    discountPercent: p.discountPercent,
    discountDays: p.discountDays,
    latePenaltyRate: p.latePenaltyRate,
    recoveryIndemnityMinor: p.recoveryIndemnityMinor,
    clauses: p.clauses,
  );
}
