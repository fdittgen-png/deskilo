// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the note about a value of an item somebody else changed, the same in the form for goods and in the one
// for services.
import '../../l10n/app_localizations.dart';
import '../failure/item_column.dart';
import '../failure/moved_value.dart';
import '../i18n/app_format.dart';
import 'moved_values.dart';

/// A text longer than this is not repeated on the button that takes it.
const _onButton = 24;

/// A text longer than this is cut in the sentence: the field shows it whole once it is taken.
const _inSentence = 80;

/// What the page knows of a value that the value itself does not say: the field's own label, where the sentence has no name
/// for it, and the words for what was seen and for what is stored now where that is an id or a code.
typedef MovedValueLabels = ({String field, String? seen, String? now});

/// The words for [value]: an amount of [currency], a switch, or the text or number stored.
MovedValueWords itemMovedValueWords(
  AppLocalizations l10n,
  AppFormat format,
  MovedValue value, {
  String? currency,
  MovedValueLabels labels = (field: '', seen: null, now: null),
}) {
  final now = labels.now ?? value.label ?? _said(l10n, format, value.column, value.now, currency);
  final seen = labels.seen ?? _said(l10n, format, value.column, value.seen, currency);
  final sentence = l10n.movedValueSentence(l10n.movedValueWhat(value.column, labels.field), _cut(now), _cut(seen));
  return (
    sentence: [sentence, ?_when(l10n, format, value)].join(' '),
    take: now.length > _onButton ? l10n.movedValueTakeText : l10n.movedValueTake(now),
  );
}

/// [text] as the sentence shows it.
String _cut(String text) => text.length <= _inSentence ? text : '${text.substring(0, _inSentence).trimRight()}…';

/// The words for what the [column] of an item has [stored].
String _said(AppLocalizations l10n, AppFormat format, String column, Object? stored, String? currency) => switch (stored) {
  null || '' => column == ItemColumn.vatRate ? l10n.movedValueStandardRate : l10n.movedValueNone,
  final bool on => column == ItemColumn.active ? l10n.movedValueActive(on ? 'yes' : 'no') : l10n.movedValueSwitch(on ? 'yes' : 'no'),
  final int minor when column.endsWith('_cents') => format.money(minor, currency: currency),
  final String day when column == ItemColumn.promoFrom || column == ItemColumn.promoUntil => _day(format, day),
  _ => '$stored',
};

/// The stored [day] in the format of the business.
String _day(AppFormat format, String day) => switch (DateTime.tryParse(day)) {
  final date? => format.calendarDay(date),
  null => day,
};

/// Who changed [value] and when, as far as the server says it; null when it does not.
String? _when(AppLocalizations l10n, AppFormat format, MovedValue value) => switch ((value.changedAt, value.changedBy)) {
  (null, _) => null,
  (final at?, null) => l10n.movedValueWhen(format.date(at)),
  (final at?, final by?) => l10n.movedValueBy(by, format.date(at)),
};
