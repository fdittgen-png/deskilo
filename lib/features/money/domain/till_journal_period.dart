// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the French till journal's periods: a month or a year is closed once,
// after it ended, complete and with every entry of it signed (counter_period_close_v1, #4929);
// a closed period is kept as an archive the app writes and verifies
// (counter_journal_archive_v1, till_journal_archive.dart).
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, yearMonth;

import 'till_journal.dart';
import 'till_journal_archive.dart';
import 'till_journal_manifest.dart';

/// What a close covers. The wire word is [wire]; the journal's entry kind is `<wire>_close`.
enum TillPeriodKind {
  month('month'),
  year('year');

  const TillPeriodKind(this.wire);
  final String wire;

  /// The journal entry kind of this close.
  TillJournalKind get entryKind =>
      this == month ? TillJournalKind.monthClose : TillJournalKind.yearClose;

  /// The period's label as the server reads it: `YYYY-MM` for a month, `YYYY` for a year.
  String periodOf(DateTime day) => this == month ? yearMonth(day.year, day.month) : '${day.year}';

  /// The period of this kind just before the one [today] is in: last month, or the last fiscal year, named by the year
  /// it starts in on the first of [fiscalStartMonth] (`counter.fiscal_year_start_month`).
  String periodBefore(DateTime today, {int fiscalStartMonth = 1}) => this == month
      ? (today.month == 1 ? yearMonth(today.year - 1, 12) : yearMonth(today.year, today.month - 1))
      : '${(today.month >= fiscalStartMonth ? today.year : today.year - 1) - 1}';

  static TillPeriodKind? ofEntry(String kind) =>
      switch (TillJournalKind.fromWire(kind)) {
        TillJournalKind.monthClose => month,
        TillJournalKind.yearClose => year,
        _ => null,
      };
}

/// A closed period: its journal entry and what it states.
class TillPeriodClose {
  const TillPeriodClose({
    required this.entryId,
    required this.kind,
    required this.period,
    required this.position,
    required this.hash,
    this.signed = false,
    this.replayed = false,
  });

  /// The answer of counter_period_close_v1 for a close of [kind].
  factory TillPeriodClose.fromAnswer(Object? answer, TillPeriodKind kind) {
    final r = JsonReader.of(answer, context: 'till_period_close');
    return TillPeriodClose(
      entryId: r.string('entry_id'),
      kind: kind,
      period: JsonReader.of(
        r.raw('body'),
        context: 'till_period_close_body',
      ).string('period'),
      position: r.integer('position'),
      hash: r.string('hash'),
      replayed: r.boolOr('replayed', fallback: false),
    );
  }

  /// A row of counter_journal_entries whose kind is a month or year close.
  static TillPeriodClose? fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'till_period_close_row');
    final kind = TillPeriodKind.ofEntry(r.string('kind'));
    if (kind == null) return null;
    return TillPeriodClose(
      entryId: r.string('id'),
      kind: kind,
      // the body is the canonical text the server wrote; a body that is not JSON throws for the caller to trace
      period: JsonReader.of(
        jsonDecode(r.string('body')),
        context: 'till_period_close_body',
      ).string('period'),
      position: r.integer('position'),
      hash: r.string('hash'),
      signed: r.stringOr('signature').isNotEmpty,
    );
  }

  final String entryId;
  final TillPeriodKind kind;
  final String period;
  final int position;
  final String hash;
  final bool signed;
  final bool replayed;
}

/// What counter_journal_archive_v1 answers: the entries of a closed period, where each stream starts, the bounds the
/// close froze, the close itself and every public key of the business.
class TillJournalArchiveData {
  const TillJournalArchiveData({
    required this.period,
    required this.entries,
    this.startsAt = const {},
    this.publicKey = '',
    this.keys = const [],
    this.close,
    this.streams = const {},
    this.statesBounds = false,
    this.kind = '',
  });

  factory TillJournalArchiveData.fromAnswer(Object? answer) {
    final r = JsonReader.of(answer, context: 'till_journal_archive');
    final starts = r.objectOrEmpty('starts_at');
    return TillJournalArchiveData(
      period: r.string('period'),
      publicKey: r.stringOr('public_key'),
      kind: r.stringOr('kind'),
      keys: [for (final k in r.list('keys')) TillJournalKey.fromJson(k)],
      close: TillJournalCloseRef.fromJson(r.raw('close')),
      streams: tillJournalBoundsOf(r.objectOrEmpty('streams')),
      statesBounds: r.boolOr('states_bounds', fallback: false),
      entries: [
        for (final e in r.list('entries'))
          TillJournalEntry.fromJson(
            JsonReader.of(e, context: 'till_journal_entry').json,
          ),
      ],
      startsAt: {
        for (final MapEntry(:key, :value) in starts.entries)
          key: (
            position: JsonReader.of(
              value,
              context: 'till_journal_start',
            ).integer('position'),
            hash: JsonReader.of(
              value,
              context: 'till_journal_start',
            ).string('hash'),
          ),
      },
    );
  }

  final String period;
  final List<TillJournalEntry> entries;
  final Map<String, TillJournalPoint> startsAt;
  final String publicKey;
  final List<TillJournalKey> keys;
  final TillJournalCloseRef? close;
  final Map<String, TillJournalBounds> streams;

  /// Whether the close states its bounds (one sealed before they were stated is read from its dates).
  final bool statesBounds;

  /// `month_close` or `year_close`.
  final String kind;

  /// The archive's bytes, as the business keeps them.
  Uint8List toBytes() => buildTillJournalArchive(
    entries: entries,
    period: period,
    startsAt: startsAt,
    publicKey: publicKey,
    facts: TillJournalCloseFacts(
      keys: keys,
      close: close,
      streams: streams,
      statesBounds: statesBounds,
      kind: kind,
    ),
  );
}

/// The French till journal's commands and reads.
abstract interface class TillJournalPort {
  /// The month and year closes of [workspaceId], newest first.
  Future<List<TillPeriodClose>> closes(String workspaceId);

  /// Closes [period] once; the same period closed again answers the first close.
  Future<TillPeriodClose> closePeriod(
    String workspaceId, {
    required String requestId,
    required TillPeriodKind kind,
    required String period,
  });

  /// The archive of a closed period.
  Future<TillJournalArchiveData> archive(
    String workspaceId,
    String closeEntryId,
  );

  /// The fingerprints of every public key of the business, read apart from any archive: what a verification trusts.
  Future<Set<String>> keyFingerprints(String workspaceId);
}
