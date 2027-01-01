// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #925 — one number series of a workspace: how a journal's documents are
// numbered. The NUMBERS are drawn in the database (`next_document_number`,
// 0164) inside the transaction that issues the document — gapless, O(1),
// and serialised only against writers of the same series. This is the
// owner's view of the format and the counter, never a way to take one.
import 'date_text.dart';
import 'number_journal.dart';

enum NumberDatePart { none, year, yearMonth }

enum NumberReset { never, yearly, monthly }

class NumberSequence {
  const NumberSequence({
    required this.journal,
    this.prefix = '',
    this.suffix = '',
    this.datePart = NumberDatePart.year,
    this.digits = 4,
    this.reset = NumberReset.yearly,
    this.nextValue = 1,
    this.periodKey = '',
    this.stored = false,
  });

  /// What the series numbers, as stored; read it as [kind].
  final String journal;

  /// [journal] decoded: a name this app does not know is
  /// [NumberJournal.unknown].
  NumberJournal get kind => NumberJournal.fromWire(journal);
  final String prefix;
  final String suffix;
  final NumberDatePart datePart;

  /// Width of the counter, zero-padded. 1–9.
  final int digits;

  /// When the counter starts again at 1. A reset series is still
  /// gapless within each period.
  final NumberReset reset;

  /// The next number that will be TAKEN. Raised, never lowered.
  final int nextValue;

  /// The period [nextValue] belongs to ('' for a never-resetting series).
  final String periodKey;

  /// #2356 — whether the workspace has this series as a row, rather than
  /// the default the screen shows for one never touched. A credit note
  /// draws from its own series only once that series was saved.
  final bool stored;

  /// The stored names of [NumberJournal.offered], the series every
  /// workspace has.
  static List<String> get journals => [for (final j in NumberJournal.offered) j.wire];

  /// #1320 — the restarts a date part can carry. A number restarts at most
  /// as often as it prints its date, or it prints an earlier number again.
  /// Mirrors `number_sequence_pair_valid` (0217).
  static List<NumberReset> resetsFor(NumberDatePart datePart) =>
      switch (datePart) {
        NumberDatePart.none => const [NumberReset.never],
        NumberDatePart.year => const [NumberReset.never, NumberReset.yearly],
        NumberDatePart.yearMonth => NumberReset.values,
      };

  /// The restart a series is drawn with: [reset] when [datePart] can carry
  /// it, otherwise the finest one it can. Mirrors
  /// `number_sequence_effective_reset` (0217).
  static NumberReset effectiveReset(NumberDatePart datePart, NumberReset reset) {
    final allowed = resetsFor(datePart);
    return allowed.contains(reset) ? reset : allowed.last;
  }

  /// Whether this series restarts no more often than it prints its date.
  bool get isValidPair => resetsFor(datePart).contains(reset);

  /// Whether saving this draft over [saved] prints less of the date on a
  /// series that already issued numbers, under the same prefix and suffix
  /// — 2026-0005 and 2027-0005 would both read INV-0005. The refusal of
  /// `set_number_sequence` (0217), shown before Save.
  bool removesDateFrom(NumberSequence saved) =>
      datePart.index < saved.datePart.index &&
      saved.nextValue > 1 &&
      prefix == saved.prefix &&
      suffix == saved.suffix;

  /// #928 — what an untouched series looks like, journal by journal;
  /// mirrors `number_sequence_defaults` (0165) and is pinned equal to it
  /// by test. A member number never resets and carries no year.
  static NumberSequence defaultsFor(String journal) => NumberSequence(
    journal: journal,
    prefix: switch (journal) {
      'invoice' => 'INV-',
      'credit_note' => 'CN-',
      'vat_declaration' => 'DECL-',
      'member' => 'M-',
      'payment' => 'PAY-',
      'quote' => 'QUO-',
      'order' => 'ORD-',
      'purchase_order' => 'PO-',
      _ => '',
    },
    datePart: journal == 'member' ? NumberDatePart.none : NumberDatePart.year,
    reset: journal == 'member' ? NumberReset.never : NumberReset.yearly,
  );

  static const String keyJournal = 'journal';
  static const String keyPrefix = 'prefix';
  static const String keySuffix = 'suffix';
  static const String keyDatePart = 'date_part';
  static const String keyDigits = 'digits';
  static const String keyReset = 'reset';
  static const String keyNextValue = 'next_value';
  static const String keyPeriodKey = 'period_key';

  factory NumberSequence.fromDb(Map<String, dynamic> row) => NumberSequence(
    journal: row[keyJournal] as String? ?? '',
    prefix: row[keyPrefix] as String? ?? '',
    suffix: row[keySuffix] as String? ?? '',
    datePart: switch (row[keyDatePart] as String? ?? 'year') {
      'none' => NumberDatePart.none,
      'year_month' => NumberDatePart.yearMonth,
      _ => NumberDatePart.year,
    },
    digits: ((row[keyDigits] as num?)?.toInt() ?? 4).clamp(1, 9),
    reset: switch (row[keyReset] as String? ?? 'yearly') {
      'never' => NumberReset.never,
      'monthly' => NumberReset.monthly,
      _ => NumberReset.yearly,
    },
    nextValue: (row[keyNextValue] as num?)?.toInt() ?? 1,
    periodKey: row[keyPeriodKey] as String? ?? '',
    stored: true,
  );

  static String datePartWire(NumberDatePart p) => switch (p) {
    NumberDatePart.none => 'none',
    NumberDatePart.year => 'year',
    NumberDatePart.yearMonth => 'year_month',
  };

  static String resetWire(NumberReset r) => switch (r) {
    NumberReset.never => 'never',
    NumberReset.yearly => 'yearly',
    NumberReset.monthly => 'monthly',
  };

  /// The first number with one digit more than [digits], said as soon as the next number is in the last tenth of those with
  /// [digits] (9000 of 9999, 9 of 9); null before that, and once the series is past it.
  int? get longerFrom {
    var first = 1;
    for (var i = 0; i < digits; i++) {
      first *= 10;
    }
    return nextValue < first && nextValue * 10 >= first * 9 ? first : null;
  }

  /// What [value] would read, on [at] — mirrors `number_sequence_format`
  /// for the live preview while the owner types; the server's own
  /// preview is the truth once saved.
  String format(int value, DateTime at) {
    final y = at.year.toString().padLeft(4, '0');
    final m = twoDigits(at.month);
    final date = switch (datePart) {
      NumberDatePart.none => '',
      NumberDatePart.year => '$y-',
      NumberDatePart.yearMonth => '$y-$m-',
    };
    return '$prefix$date${value.toString().padLeft(digits, '0')}$suffix';
  }

  /// The counter of [number] read back through this series' pattern
  /// ([format]'s inverse): the prefix, the date part and the suffix taken
  /// off, the zero-padded counter left; null when [number] is not one of
  /// this series'.
  int? counterOf(String number) {
    final date = switch (datePart) {
      NumberDatePart.none => '',
      NumberDatePart.year => r'\d{4}-',
      NumberDatePart.yearMonth => r'\d{4}-\d{2}-',
    };
    final match = RegExp(
      '^${RegExp.escape(prefix)}$date(\\d+)${RegExp.escape(suffix)}\$',
    ).firstMatch(number.trim());
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  NumberSequence copyWith({
    String? prefix,
    String? suffix,
    NumberDatePart? datePart,
    int? digits,
    NumberReset? reset,
    int? nextValue,
    bool? stored,
  }) => NumberSequence(
    journal: journal,
    prefix: prefix ?? this.prefix,
    suffix: suffix ?? this.suffix,
    datePart: datePart ?? this.datePart,
    digits: digits ?? this.digits,
    reset: reset ?? this.reset,
    nextValue: nextValue ?? this.nextValue,
    periodKey: periodKey,
    stored: stored ?? this.stored,
  );

  @override
  bool operator ==(Object other) =>
      other is NumberSequence &&
      other.journal == journal &&
      other.prefix == prefix &&
      other.suffix == suffix &&
      other.datePart == datePart &&
      other.digits == digits &&
      other.reset == reset &&
      other.nextValue == nextValue &&
      other.periodKey == periodKey &&
      other.stored == stored;

  @override
  int get hashCode => Object.hash(
    journal, prefix, suffix, datePart, digits, reset, nextValue, periodKey,
    stored,
  );
}
