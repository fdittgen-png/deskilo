// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- the DSFinV-K versions this app writes, each pinned with where its structure comes from, and the rule
// that picks one for a record: its RECORDING date, never the date of the export. The BMF publication of 30 October 2026
// makes DSFinV-K 3.0 optional for records made after 31 December 2027 and applicable to records made after
// 31 December 2028; the historical writer (2.4) stays the one for every record made before, whenever it is exported.
// The early, optional use of 3.0 for records of 2028 is not taken: 2.4 stays valid for them.

/// A DSFinV-K version no writer of this app knows: refused, never guessed.
class DsfinvkVersionUnknown implements Exception {
  const DsfinvkVersionUnknown(this.version);

  final String version;

  @override
  String toString() => 'DsfinvkVersionUnknown($version)';
}

/// Where a version's structure comes from, and what was checked against it.
class DsfinvkProvenance {
  const DsfinvkProvenance({required this.publication, required this.published, required this.source, required this.schemaCheck});

  /// The publication that defines the version.
  final String publication;

  /// Its date (ISO 8601).
  final String published;

  /// Where the tables and columns written here were taken from.
  final String source;

  /// What the written files were checked against; `NOT RUN` when no official schema or test data was at hand.
  final String schemaCheck;
}

/// A version of the DSFinV-K this app writes.
enum DsfinvkVersion {
  /// The historical writer: every record made up to 31 December 2028.
  v24(
    '2.4',
    DsfinvkProvenance(
      publication: 'BMF, Digitale Schnittstelle der Finanzverwaltung für Kassensysteme (DSFinV-K), Version 2.4',
      published: 'the version in force before 3.0 (its date is not pinned here)',
      source: 'the DSFinV-K 2.4 description of the export (Stammdatenmodul, Kassenabschlussmodul, Einzelaufzeichnungsmodul) '
          'and its index.xml conventions (UTF-8, comma, CRLF, text in double quotes, decimal point)',
      schemaCheck: 'NOT RUN: the official index.xml and test data were not checked against the written files',
    ),
  ),

  /// Records made after 31 December 2028.
  v30(
    '3.0',
    DsfinvkProvenance(
      publication: 'BMF, aktuelle Version der DSFinV-K (Version 3.0), bekanntgemacht am 30. Oktober 2026',
      published: '2026-10-30',
      source: 'the 2.4 structure with the published changes of 3.0: Z_NR, BON_NR and TSE_ID are text, TSE_VORGANGSDATEN '
          'is mandatory, TA_NR links each line to its TSE transaction, the billing unit (ABRECHNUNGSKREIS) is in the receipt header',
      schemaCheck: 'NOT RUN: the official 3.0 schema files were not obtained; the published changes were applied by hand',
    ),
  );

  const DsfinvkVersion(this.id, this.provenance);

  /// As the export names it (`2.4`, `3.0`).
  final String id;
  final DsfinvkProvenance provenance;

  /// The version named [id]; an unknown one is refused.
  static DsfinvkVersion parse(String id) => values.firstWhere((v) => v.id == id, orElse: () => throw DsfinvkVersionUnknown(id));
}

/// The last day whose records the historical writer writes (BMF, 30 October 2026: 3.0 applies after it).
final DateTime dsfinvkHistoricalUntil = DateTime.utc(2028, 12, 31);

/// The version a record made on the business day [recorded] is written in.
DsfinvkVersion dsfinvkVersionFor(DateTime recorded) {
  final day = DateTime.utc(recorded.year, recorded.month, recorded.day);
  return day.isAfter(dsfinvkHistoricalUntil) ? DsfinvkVersion.v30 : DsfinvkVersion.v24;
}
