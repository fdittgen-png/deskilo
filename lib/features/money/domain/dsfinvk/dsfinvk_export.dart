// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- the DSFinV-K export of a period as one archive: each record written in the version of its recording
// date (one folder per version: a period crossing 31 December 2028 gives two), the provider's TSE export attached
// unchanged as the operator supplied it, and a provenance note saying which versions were written, from what, and
// what was not checked. The same period gives the same bytes: every entry carries one fixed time, in one order.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/time/workspace_calendar.dart' show workspaceLocationOf;

import '../archive_bundle.dart' show zipBundle;
import 'dsfinvk_period.dart';
import 'dsfinvk_rows.dart';
import 'dsfinvk_version.dart';
import 'dsfinvk_writer.dart';

/// The provider's TSE export, as the operator supplied it: its file name and its bytes, never changed.
typedef DsfinvkProviderExport = ({String name, List<int> bytes});

/// The written archive: its bytes and fingerprint, the versions it holds, how many files.
typedef DsfinvkArchive = ({Uint8List bytes, String sha256, List<DsfinvkVersion> versions, int files, int unclosed});

/// An instant on the clock of [p]'s own time zone, as the server named it: the export reads no device and no app state,
/// so the same period gives the same bytes on every device.
DateTime Function(DateTime) _wallOf(DsfinvkPeriod p) {
  final location = workspaceLocationOf(p.timeZone);
  return (instant) {
    final t = tz.TZDateTime.from(instant, location);
    return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
  };
}

/// The archive of [p], on its own time zone's clock; [software] names the release that wrote it.
DsfinvkArchive dsfinvkExport(DsfinvkPeriod p, {required String software, DsfinvkProviderExport? provider}) {
  final wall = _wallOf(p);
  final bons = dsfinvkBons(p, wall);
  final byVersion = <DsfinvkVersion, List<DsfinvkBon>>{};
  for (final b in bons) {
    (byVersion[dsfinvkVersionFor(b.day)] ??= []).add(b);
  }
  // a period with no record still says what it covers: in the version of its first day
  if (byVersion.isEmpty) byVersion[dsfinvkVersionFor(p.from)] = [];
  final versions = byVersion.keys.toList()..sort((a, b) => a.index.compareTo(b.index));
  final unclosed = bons.where((b) => b.closeAt == null).length;
  final files = <String, List<int>>{
    for (final v in versions)
      for (final MapEntry(:key, :value) in dsfinvkFiles(v, p, byVersion[v]!, wall, software: software).entries)
        'dsfinvk_${v.id}/$key': utf8.encode(value),
    if (provider != null) 'tse/${_safeName(provider.name)}': provider.bytes,
    'provenance.txt': utf8.encode(_provenance(p, versions, byVersion, unclosed, provider)),
  };
  final bytes = zipBundle(files);
  return (bytes: bytes, sha256: sha256.convert(bytes).toString(), versions: versions, files: files.length, unclosed: unclosed);
}

String _safeName(String name) {
  final base = name.split(RegExp(r'[\\/]')).last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  return base.isEmpty ? 'provider_export' : base;
}

String _day(DateTime d) => dsfinvkDateTime(d).substring(0, 10);

String _provenance(DsfinvkPeriod p, List<DsfinvkVersion> versions, Map<DsfinvkVersion, List<DsfinvkBon>> byVersion, int unclosed,
    DsfinvkProviderExport? provider) {
  final b = StringBuffer()
    ..write('DSFinV-K export of ${p.business.name}, ${_day(p.from)} to ${_day(p.to)} (${p.timeZone})\r\n')
    ..write('Each record is written in the version of its recording date: up to ${_day(dsfinvkHistoricalUntil)} 2.4, after it 3.0.\r\n');
  for (final v in versions) {
    b
      ..write('\r\ndsfinvk_${v.id}: ${byVersion[v]!.length} records\r\n')
      ..write('  publication: ${v.provenance.publication} (${v.provenance.published})\r\n')
      ..write('  structure: ${v.provenance.source}\r\n')
      ..write('  schema check: ${v.provenance.schemaCheck}\r\n');
  }
  b
    ..write('\r\nRecords of a day without a day close (filed under close 0): $unclosed\r\n')
    ..write(provider == null
        ? 'The TSE provider\'s export is not attached.\r\n'
        : 'The TSE provider\'s export is attached unchanged as supplied: tse/${_safeName(provider.name)} '
            '(sha256 ${sha256.convert(provider.bytes)})\r\n')
    ..write('Submitting this export to the tax authority is the operator\'s act.\r\n');
  return b.toString();
}
