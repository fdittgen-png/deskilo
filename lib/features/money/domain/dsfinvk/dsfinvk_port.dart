// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- what the DSFinV-K export and the registration sheet ask of the server: the period's records, the record of
// an export, and the registration facts of § 146a(4) AO (the tills and the TSEs from what is stored). The server
// decides who may: the export right, the German TSE flag, every till of the period closed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;

import 'dsfinvk_period.dart';
import 'dsfinvk_version.dart';

export 'dsfinvk_period.dart' show DsfinvkPeriod;
export 'dsfinvk_version.dart' show DsfinvkVersion;

/// A till as the registration names it: in use from [start], until [end] (null while it is in use).
typedef TseRegistrationTill = ({String id, String name, DateTime? start, DateTime? end});

/// A TSE as the registration names it, from its signed transactions: in use from [start], until [end] (null while in
/// use: no successor has signed after it).
typedef TseRegistrationUnit = ({String serial, DateTime? start, DateTime? end});

/// What the business reports for its tills and TSEs; [type] names the TSE as connected (provider and environment).
class TseRegistration {
  const TseRegistration({required this.business, required this.tills, required this.units, required this.type, required this.certifications});

  final String business;
  final List<TseRegistrationTill> tills;
  final List<TseRegistrationUnit> units;
  final String type;

  /// The TSE certification references the owner recorded (#4932).
  final List<String> certifications;

  factory TseRegistration.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_tse_registration');
    final tse = r.objectOrNull('tse');
    final provider = tse?.objectOrNull('provider');
    DateTime? at(JsonReader x, String key) => x.dateTimeOrNull(key)?.toUtc();
    return TseRegistration(
      business: r.objectOrNull('business')?.stringOr('name') ?? '',
      tills: [
        for (final t in r.list('tills'))
          switch (JsonReader.of(t, context: 'counter_tse_registration.tills')) {
            final x => (id: x.string('id'), name: x.stringOr('name'), start: at(x, 'created_at'), end: at(x, 'ended_at')),
          },
      ],
      units: [
        for (final u in tse?.list('units') ?? const <Object?>[])
          switch (JsonReader.of(u, context: 'counter_tse_registration.units')) {
            final x => (serial: x.string('serial'), start: at(x, 'first_use'), end: x.raw('replaced_at') == null ? null : at(x, 'last_use')),
          },
      ],
      type: provider == null ? '' : '${provider.stringOr('provider')} (${provider.stringOr('environment')})',
      certifications: [
        for (final c in r.list('certifications')) JsonReader.of(c, context: 'counter_tse_registration.certifications').stringOr('reference'),
      ],
    );
  }
}

/// An export the app wrote, as it is recorded: the business days it covers, the versions it holds, its fingerprint,
/// its size, how many files, and whether the provider's TSE export is attached.
typedef DsfinvkExportFacts = ({DateTime from, DateTime to, List<DsfinvkVersion> versions, String sha256, int bytes, int files, bool providerExport});

/// How an export was recorded: [repeated] when an earlier export of the period had the same bytes.
typedef DsfinvkRecorded = ({bool repeated});

abstract interface class DsfinvkPort {
  /// The records of the business days [from] to [to].
  Future<DsfinvkPeriod> period(String workspaceId, {required DateTime from, required DateTime to});

  /// Records an export the app wrote.
  Future<DsfinvkRecorded> record(String workspaceId, DsfinvkExportFacts export);

  /// The registration facts of the business.
  Future<TseRegistration> registration(String workspaceId);
}

/// A business day as the server reads it (`2026-12-07`).
String dsfinvkDay(DateTime d) => isoDay(d);
