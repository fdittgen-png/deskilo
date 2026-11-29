// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 (FIN-08) -- what an accounting export keeps between runs: per issuer site (none = the business as a whole), target and format,
// the format's own settings. DATEV's are the consultant and client numbers, the account length, the first debtor and creditor
// account, the cost centre and whether the voucher PDFs travel with the file. An export starts from its profile and the log names it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The format the DATEV settings belong to (`accounting_format.dart`).
const datevProfileFormat = 'datev';

/// The settings a DATEV profile keeps (the server checks each, 1024).
class DatevProfileSettings {
  const DatevProfileSettings({
    this.consultantNumber = '',
    this.clientNumber = '',
    this.accountLength = 4,
    this.debtorBase = 10000,
    this.creditorBase = 70000,
    this.costCentre = '',
    this.voucherLinks = true,
  });

  factory DatevProfileSettings.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'accounting_export_profiles.settings');
    return DatevProfileSettings(
      consultantNumber: r.stringOr('consultant_number'),
      clientNumber: r.stringOr('client_number'),
      accountLength: r.intOrNull('account_length') ?? 4,
      debtorBase: r.intOrNull('debtor_base') ?? 10000,
      creditorBase: r.intOrNull('creditor_base') ?? 70000,
      costCentre: r.stringOr('cost_centre'),
      voucherLinks: r.boolOr('voucher_links', fallback: true),
    );
  }

  final String consultantNumber;
  final String clientNumber;
  final int accountLength;
  final int debtorBase;
  final int creditorBase;
  final String costCentre;
  final bool voucherLinks;

  Map<String, Object?> toJson() => {
    'consultant_number': consultantNumber,
    'client_number': clientNumber,
    'account_length': accountLength,
    'debtor_base': debtorBase,
    'creditor_base': creditorBase,
    'cost_centre': costCentre,
    'voucher_links': voucherLinks,
  };
}

/// One profile of a business.
class AccountingExportProfile {
  const AccountingExportProfile({
    required this.id,
    required this.siteId,
    required this.target,
    required this.formatId,
    required this.settings,
    required this.retired,
  });

  factory AccountingExportProfile.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'accounting_export_profiles');
    return AccountingExportProfile(
      id: r.string('id'),
      siteId: r.stringOrNull('site_id') ?? r.stringOrNull('issuer_site_id'),
      target: r.string('target'),
      formatId: r.string('format_id'),
      settings: DatevProfileSettings.fromJson(r.objectOrEmpty('settings')),
      retired: r.boolOr('retired', fallback: false) || r.stringOrNull('retired_at') != null,
    );
  }

  final String id;

  /// The issuer site; null = the business as a whole.
  final String? siteId;
  final String target;
  final String formatId;
  final DatevProfileSettings settings;

  /// Retired: not offered to a new export, kept on the exports that named it.
  final bool retired;

  AccountingExportProfile copyWith({DatevProfileSettings? settings, bool? retired}) => AccountingExportProfile(
    id: id,
    siteId: siteId,
    target: target,
    formatId: formatId,
    settings: settings ?? this.settings,
    retired: retired ?? this.retired,
  );
}

/// Reads and keeps the accounting export profiles of a business.
abstract interface class AccountingExportProfileRepository {
  /// Every profile, active and retired.
  Future<List<AccountingExportProfile>> profiles(String workspaceId);

  /// A new profile ([id] null: [siteId], [target], [formatId]) or the new settings of [id].
  Future<AccountingExportProfile> save(
    String workspaceId, {
    String? id,
    String? siteId,
    String target = 'datev',
    String formatId = datevProfileFormat,
    required DatevProfileSettings settings,
    required String requestId,
  });

  /// Retires [id], or brings it back.
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId});
}
