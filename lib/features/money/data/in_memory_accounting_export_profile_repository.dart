// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- the accounting export profiles kept in memory (the Demo's, and the tests'), under the rules the server applies: one active
// profile per issuer, target and format, the numbers checked, nothing deleted.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/accounting_export_profile.dart';

class InMemoryAccountingExportProfiles implements AccountingExportProfileRepository {
  InMemoryAccountingExportProfiles();

  /// The Demo's business keeps the numbers of its accountant's file for the whole business (DATEV, SKR03-length accounts).
  InMemoryAccountingExportProfiles.starter(String workspaceId) {
    _byWorkspace[workspaceId] = [
      AccountingExportProfile(
        id: '$workspaceId-profile-${_next++}',
        siteId: null,
        target: _target,
        formatId: datevProfileFormat,
        settings: const DatevProfileSettings(consultantNumber: '1234567', clientNumber: '12345'),
        retired: false,
      ),
    ];
  }

  final Map<String, List<AccountingExportProfile>> _byWorkspace = {};
  int _next = 0;
  static const _target = 'datev';

  List<AccountingExportProfile> _of(String workspaceId) => _byWorkspace.putIfAbsent(workspaceId, () => []);

  PostgrestException _refused(String detail) =>
      PostgrestException(message: 'accounting export profile: $detail', code: DkCode.dkx05, details: detail);

  void _check(DatevProfileSettings s) {
    if (!RegExp(r'^[0-9]{1,7}$').hasMatch(s.consultantNumber)) throw _refused('consultant_number');
    if (!RegExp(r'^[0-9]{1,5}$').hasMatch(s.clientNumber)) throw _refused('client_number');
    if (s.accountLength < 4 || s.accountLength > 8) throw _refused('account_length');
    if (s.debtorBase < 0) throw _refused('debtor_base');
    if (s.creditorBase < 0) throw _refused('creditor_base');
    if (s.costCentre.length > 40) throw _refused('cost_centre');
  }

  @override
  Future<List<AccountingExportProfile>> profiles(String workspaceId) async => [..._of(workspaceId)];

  @override
  Future<AccountingExportProfile> save(
    String workspaceId, {
    String? id,
    String? siteId,
    required DatevProfileSettings settings,
    required String requestId,
  }) async {
    final all = _of(workspaceId);
    _check(settings);
    if (id != null) {
      final at = all.indexWhere((p) => p.id == id);
      if (at < 0) throw _refused('accounting_export_profile_unknown');
      return all[at] = all[at].copyWith(settings: settings);
    }
    if (all.any((p) => !p.retired && p.siteId == siteId && p.target == _target && p.formatId == datevProfileFormat)) throw _refused('profile_taken');
    final made = AccountingExportProfile(
      id: '$workspaceId-profile-${_next++}',
      siteId: siteId,
      target: _target,
      formatId: datevProfileFormat,
      settings: settings,
      retired: false,
    );
    all.add(made);
    return made;
  }

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _of(workspaceId);
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0) throw _refused('accounting_export_profile_unknown');
    final p = all[at];
    if (!retired && p.retired && all.any((o) => !o.retired && o.siteId == p.siteId && o.target == p.target && o.formatId == p.formatId)) {
      throw _refused('profile_taken');
    }
    all[at] = p.copyWith(retired: retired);
  }
}
