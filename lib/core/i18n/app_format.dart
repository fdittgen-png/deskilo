// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../format/amount_input.dart';
import '../format/cents.dart';
import '../format/decimal_input.dart';
import '../settings/setting_defaults.g.dart';
import '../time/personal_day.dart';
import '../time/workspace_time.dart';
import 'format_prefs.dart';
import 'money_format.dart';
import 'rate_format.dart';

/// THE formatting seam (#711): every number, amount, date and time a
/// member reads goes through here, in THEIR format locale, with the
/// WORKSPACE's currency and clock.
///
/// Pure: takes what it needs, touches nothing global. The one global —
/// `Intl.defaultLocale` — is set by [FormatController] when the locale
/// resolves, so the two dozen `DateFormat.MMMd()` calls the app grew
/// before this seam existed stop formatting in `en_US` (#701). New code
/// should call this rather than relying on that.
class AppFormat {
  const AppFormat({
    required this.locale,
    required this.currencyCode,
    this.clock = ClockPref.auto,
    this.timeZoneMode = TimeZoneMode.workspace,
    this.weekStart = WeekStartPref.locale,
    this.clockRegion,
  });

  /// #4818 -- on a business surface, the business's country (ISO 3166-1 alpha-2): an `auto` clock follows that
  /// country's convention, whatever the reading language (a Paris business reads 24-hour times in English). Null on a
  /// personal surface, where the person's own format locale decides.
  final String? clockRegion;

  /// The resolved format locale, e.g. `fr_CH`.
  final String locale;

  /// The WORKSPACE's ISO 4217 code — never the member's.
  final String currencyCode;

  final ClockPref clock;
  final TimeZoneMode timeZoneMode;

  /// #3648 — the chosen first day of the week; read it through
  /// `weekStartOf` (`week_start.dart`), which resolves the locale's own.
  final WeekStartPref weekStart;

  /// Whatever the tests and the pre-#711 app always assumed, except the
  /// currency: no business, no currency (#3658), so its amounts read
  /// "Currency unavailable".
  static const fallback = AppFormat(
    locale: SettingDefaults.localeDefaultLocale,
    currencyCode: '',
  );

  // ── money ────────────────────────────────────────────────────────

  /// A stored minor-unit amount as the reader's currency string:
  /// 123456 EUR → `1 234,56 €` in `fr_FR`, `€1,234.56` in `en_US`,
  /// `CHF 1'234.56` in `de_CH`; 1250 JPY → `￥1,250`, never `￥12.50`.
  String money(int minor, {String? currency}) {
    final code = currency ?? currencyCode;
    if (!isCurrencyCode(code)) return currencyUnavailableText(locale);
    final symbol = _symbol(code);
    return spaceAlphabeticSymbol(
      NumberFormat.currency(
        locale: locale,
        name: code,
        symbol: symbol,
        decimalDigits: Currencies.minorDigits(code),
      ).format(Currencies.toMajor(minor, code)),
      symbol,
    );
  }

  /// A compact money string for chips and badges: whole amounts drop
  /// their decimals (`12 €`, not `12,00 €`).
  String moneyCompact(int minor, {String? currency}) {
    final code = currency ?? currencyCode;
    if (!isCurrencyCode(code)) return currencyUnavailableText(locale);
    final digits = Currencies.minorDigits(code);
    final whole = digits > 0 && minor % Currencies.minorPerMajor(code) == 0;
    final symbol = _symbol(code);
    return spaceAlphabeticSymbol(
      NumberFormat.currency(
        locale: locale,
        name: code,
        symbol: symbol,
        decimalDigits: whole ? 0 : digits,
      ).format(Currencies.toMajor(minor, code)),
      symbol,
    );
  }

  /// #3484 — the money formatter of [code] (the workspace's when null) in the
  /// member's format locale, for a screen that formats many amounts or hands
  /// the formatter on. Documents name their own locale with `moneyFormat`.
  MoneyFormat moneyIn(String? code) =>
      moneyFormat(code ?? currencyCode, locale: locale, spaceAlphabetic: true);

  /// The money formatter of a personal surface (Me): an amount beside the
  /// amounts of other businesses, each in the currency of its own record.
  /// It names the currency without doubt (`USD 120.00` and `CAD 120.00`,
  /// never two `$120.00`: a symbol several currencies share is spelled as
  /// the code) and it never
  /// reads a missing code as the open business's currency or as the
  /// platform's default: [code] is the record's own, or nothing is shown
  /// beside the number.
  MoneyFormat moneyNamed(String code) => isCurrencyCode(code)
      ? MoneyFormat(code, locale: locale, spaceAlphabetic: true, distinct: true)
      : moneyFormat(null, locale: locale);

  /// #3484 — plain numbers in the member's format locale: `1 234,5` in
  /// fr_FR; [decimals] fixes the fraction digits.
  NumberFormat numbers({int? decimals}) => decimals == null
      ? NumberFormat.decimalPattern(locale)
      : NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: decimals);

  /// #3484 — a fraction as a percentage in the member's format locale
  /// (`0.25` → `25 %` in fr_FR); [decimals] fixes the fraction digits.
  NumberFormat percents({int? decimals}) => decimals == null
      ? NumberFormat.percentPattern(locale)
      : NumberFormat.decimalPercentPattern(locale: locale, decimalDigits: decimals);

  String _symbol(String code) =>
      NumberFormat.simpleCurrency(locale: locale, name: code).currencySymbol;

  // ── numbers ──────────────────────────────────────────────────────

  String number(num value, {int? decimals}) => decimals == null
      ? NumberFormat.decimalPattern(locale).format(value)
      : NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: decimals)
          .format(value);

  /// #5841 -- [value] as the language [locale] writes a number: for a document, whose words and numbers follow its own
  /// language and not the format of the page it is printed from.
  static String numberIn(String locale, num value) => NumberFormat.decimalPattern(locale).format(value);

  /// #4424 -- an exact quantity in the member's format locale, every digit it
  /// holds and none added (`1.5` is `1,5` in fr_FR and de_DE, `1,234.5` in
  /// en_US). No `double` in between: the whole part is grouped by the locale
  /// and the fraction kept as stored. A unit is no part of it: a number and
  /// its unit are put together where the plural of the unit is known.
  ///
  /// [grouped] off writes the whole part without grouping: the text a field
  /// is prefilled with, read back by the ungrouped input seam.
  String quantity(ExactQuantity value, {bool grouped = true}) => _exactText(value.text, grouped: grouped);

  /// #4812 -- a quantity as a page SHOWS it: rounded half away from zero to at most [shownDecimals] decimals (a third of
  /// a litre reads 0.333 l, never 0.333333 l), in the member's format. Display only: what is stored, posted, printed on a
  /// document or prefilled in a field stays exact ([quantity]).
  String shownQuantity(ExactQuantity value) {
    final step = BigInt.from(10).pow(6 - shownDecimals);
    final magnitude = (value.micro.abs() + step ~/ BigInt.two) ~/ step * step;
    return quantity(ExactQuantity.fromMicro(value.micro.isNegative ? -magnitude : magnitude));
  }

  /// #4812 -- how many decimals a shown quantity keeps: a gram of a kilogram, a millilitre of a litre.
  static const int shownDecimals = 3;

  /// #4818 -- a quantity stored as canonical text (`0.35`) in the member's format (`0,35` in de_DE); a text that is
  /// not a quantity is shown as it is, never dropped.
  String quantityText(String text) => switch (ExactQuantity.tryParse(text).value) {
    final exact? => quantity(exact),
    null => text,
  };

  /// #4424 -- an amount held in minor units with a fraction of its own
  /// (`250.5` cents of a euro is 2.505 EUR: a unit cost), in the member's
  /// format with every digit it holds and the currency's code after it. The
  /// point moves by the currency's own minor digits, as text: no double.
  String exactMinor(String minor, String currency) {
    final exponent = exponentOf(currency);
    final negative = minor.startsWith('-');
    final body = negative ? minor.substring(1) : minor;
    final point = body.indexOf('.');
    final whole = point < 0 ? body : body.substring(0, point);
    final fraction = point < 0 ? '' : body.substring(point + 1);
    final digits = (whole + fraction).padLeft(exponent + 1 + fraction.length, '0');
    final cut = digits.length - fraction.length - exponent;
    var major = digits.substring(0, cut).replaceFirst(RegExp(r'^0+(?=\d)'), '');
    var decimals = digits.substring(cut).replaceFirst(RegExp(r'0+$'), '');
    if (decimals.length < exponent) decimals = decimals.padRight(exponent, '0');
    major = decimals.isEmpty ? major : '$major.$decimals';
    return '${_exactText(negative ? '-$major' : major)} $currency';
  }

  /// #5002 -- an exact amount in major units (`9.5`, a unit price that may hold more digits than the currency's
  /// minor units) in the member's format, at least the currency's own decimals, its code after it: `9.50 EUR`.
  String exactMajor(String major, String currency) {
    final exponent = exponentOf(currency);
    final dot = major.indexOf('.');
    final whole = dot < 0 ? major : major.substring(0, dot);
    var fraction = dot < 0 ? '' : major.substring(dot + 1);
    if (fraction.length < exponent) fraction = fraction.padRight(exponent, '0');
    return '${_exactText(fraction.isEmpty ? whole : '$whole.$fraction')} $currency';
  }

  /// A canonical decimal text (`-1234.5`) in the member's format: the whole
  /// part grouped when [grouped], the fraction kept as it is.
  String _exactText(String text, {bool grouped = true}) {
    final negative = text.startsWith('-');
    final body = negative ? text.substring(1) : text;
    final dot = body.indexOf('.');
    final format = NumberFormat.decimalPattern(locale);
    final wholeDigits = dot < 0 ? body : body.substring(0, dot);
    final whole = grouped ? format.format(int.parse(wholeDigits)) : wholeDigits;
    final number = dot < 0 ? whole : '$whole${format.symbols.DECIMAL_SEP}${body.substring(dot + 1)}';
    return negative ? '${format.symbols.MINUS_SIGN}$number' : number;
  }

  /// A fraction as a percentage (`0.081` is `8.1 %`): the locale's percent
  /// pattern and the value's own precision, never a literal sign.
  String fractionPercent(num fraction) =>
      fractionPercentText(fraction, locale: locale);

  /// A rate already in percent (`20` is `20 %`, `8.1` is `8.1 %`, `9.975`
  /// keeps its three decimals): `5,5 %` in fr_FR, `7.7%` in en_GB. Files
  /// print rates with `percentText` instead.
  String ratePercent(num percent) => ratePercentText(percent, locale: locale);

  /// #3487 — the number a member typed, in this locale's separators
  /// (`parseDecimalInput`); [grouping] off for a rate, a weight or a
  /// quantity.
  num? parseNumber(String raw, {bool grouping = true}) =>
      parseDecimalInput(raw, locale: locale, grouping: grouping);

  /// #3487 — a typed amount in minor units (`parseMinorInput`).
  int? parseMinor(String raw) => parseMinorInput(raw, locale: locale);

  /// A typed amount of [currency] (the record's) in its minor units, or why
  /// it is refused (`readAmountInput`).
  AmountRead readAmount(
    String raw, {
    required String currency,
    required bool allowNegative,
  }) => readAmountInput(
    raw,
    locale: locale,
    currency: currency,
    allowNegative: allowNegative,
  );

  // ── dates and times ──────────────────────────────────────────────

  /// #3484 — [instant] on the wall clock the reader asked for (the
  /// workspace's, or the device's): what a screen shows, compares by day or
  /// hands to a picker. Replaces `.toLocal()` and `WorkspaceTime.display`,
  /// and keeps the latter's rule: a zone-carrying value (a workspace-anchored
  /// window is a [tz.TZDateTime]) already reads in its own wall clock and
  /// passes through — "Morning until 13:00" says 13:00 on a device hours away.
  DateTime wall(DateTime instant) =>
      instant is tz.TZDateTime ? instant : _wall(instant);

  /// #3484 — the date shape [shape] in the member's format locale. It formats
  /// the value it is given as it is: an instant goes through [wall] first, a
  /// calendar date or a wall-clock value does not.
  DateFormat dates(DateShape shape) => switch (shape) {
        DateShape.day => DateFormat.d(locale),
        DateShape.weekday => DateFormat.E(locale),
        DateShape.weekdayLong => DateFormat.EEEE(locale),
        DateShape.monthShort => DateFormat.MMM(locale),
        DateShape.month => DateFormat.MMMM(locale),
        DateShape.monthDay => DateFormat.MMMd(locale),
        DateShape.weekdayMonthDay => DateFormat.MMMEd(locale),
        DateShape.numeric => DateFormat.yMd(locale),
        DateShape.monthYearShort => DateFormat.yMMM(locale),
        DateShape.date => DateFormat.yMMMd(locale),
        DateShape.weekdayDate => DateFormat.yMMMEd(locale),
        DateShape.monthYear => DateFormat.yMMMM(locale),
        DateShape.longDate => DateFormat.yMMMMd(locale),
        DateShape.fullDate => DateFormat.yMMMMEEEEd(locale),
      };

  /// #3484 — a date shape and the time, as one label: the date of [instant]
  /// on the reader's wall clock and its time under their clock preference.
  String datesAndTime(DateShape shape, DateTime instant) =>
      '${dates(shape).format(_wall(instant))} ${time(instant)}';

  /// #5002 -- when something was written or decided, as a feed or a conversation shows it: the day and month and the
  /// time within the year of [now], the whole date and the time for an earlier year (a stamp of a past year always
  /// carries its year).
  String stamp(DateTime instant, {required DateTime now}) => datesAndTime(
    _wall(instant).year == _wall(now).year ? DateShape.monthDay : DateShape.date,
    instant,
  );

  /// The wall-clock the reader asked for: the workspace's, or the
  /// device's with a zone label wherever the two differ.
  DateTime _wall(DateTime instant) => switch (timeZoneMode) {
        TimeZoneMode.workspace => WorkspaceTime.wall(instant),
        TimeZoneMode.device => deviceWall(instant), // #5224 -- a TZDateTime too
      };

  /// `28 Aug 2026` / `28 août 2026` / `28.08.2026`.
  String date(DateTime instant) => DateFormat.yMMMd(locale).format(_wall(instant));

  /// A calendar day stored as `2026-08-28` (a validity date, a due day: no
  /// instant, no zone), as `28 Aug 2026`; text that is not a day is
  /// returned as it came, never blanked.
  String isoDay(String day) {
    final parsed = DateTime.tryParse(day);
    return parsed == null ? day : calendarDay(parsed);
  }

  /// A calendar day picked or computed as a date (no instant, so no zone
  /// shift), as `28 Aug 2026`.
  String calendarDay(DateTime day) => DateFormat.yMMMd(locale).format(day);

  /// `Fri 28 Aug` — the short form for chips and rows.
  String shortDate(DateTime instant) =>
      DateFormat.MMMEd(locale).format(_wall(instant));

  /// `Aug 28`, the calendar-chip form.
  String monthDay(DateTime instant) =>
      DateFormat.MMMd(locale).format(_wall(instant));

  /// `14:30` under a 24-hour clock, `2:30 PM` under a 12-hour one, and
  /// whatever the format region does under `auto`.
  /// #1150 — a WALL-CLOCK value that is not an instant: a ruler tick, a
  /// slot boundary built with `DateTime(y, m, d, 8)`. Applies the clock
  /// preference and nothing else; [time] would shift it by the zone.
  String wallTime(DateTime wall) => switch (clock) {
        ClockPref.h24 => DateFormat.Hm(locale).format(wall),
        ClockPref.h12 => DateFormat('h:mm a', locale).format(wall),
        ClockPref.auto => _autoTime(wall),
      };

  /// The time of day that is [minute] minutes after midnight, as [wallTime] writes it; 1440 is the midnight that ends the
  /// day. Every hour a page names (when a place opens, when a class starts) is written here, never by the platform, whose
  /// clock is the one of its language and not the one that was chosen.
  String timeOfDay(int minute) => wallTime(DateTime(2000, 1, 1, 0, minute));

  /// #5002 -- whether times read on a 12-hour clock: the person's choice, else the `auto` convention ([_autoTime]); a
  /// time picker follows it.
  bool get twelveHourClock => switch (clock) {
        ClockPref.h24 => false,
        ClockPref.h12 => true,
        ClockPref.auto => _autoTwelveHour(),
      };

  bool _autoTwelveHour() {
    final region = clockRegion?.toUpperCase();
    final convention = region == null || region.isEmpty
        ? locale
        : kFormatLocales.firstWhere((l) => l.endsWith('_$region'), orElse: () => locale);
    return (DateFormat.jm(convention).pattern ?? '').contains('a');
  }

  /// #4818 -- the `auto` clock: 12- or 24-hour by the convention of [clockRegion]'s own format locale when one is
  /// set (a business's country), else of [locale]; written in [locale] either way. An explicit choice never comes here.
  String _autoTime(DateTime wall) {
    return _autoTwelveHour() ? DateFormat('h:mm a', locale).format(wall) : DateFormat.Hm(locale).format(wall);
  }

  String time(DateTime instant) {
    final wall = _wall(instant);
    return switch (clock) {
      ClockPref.h24 => DateFormat.Hm(locale).format(wall),
      ClockPref.h12 => DateFormat('h:mm a', locale).format(wall),
      ClockPref.auto => _autoTime(wall),
    };
  }

  /// `28 Aug 2026 · 14:30`.
  String dateTime(DateTime instant) => '${date(instant)} · ${time(instant)}';

  /// The zone label a device-clock reader needs beside a time: '' when
  /// the two clocks agree, `CET` / `UTC+1` otherwise.
  String zoneSuffix(DateTime instant) {
    if (timeZoneMode == TimeZoneMode.workspace) return '';
    final device = deviceWall(instant);
    final workspace = WorkspaceTime.wall(instant);
    if (device.hour == workspace.hour && device.minute == workspace.minute) {
      return '';
    }
    return device.timeZoneName;
  }

  AppFormat copyWith({
    String? locale,
    String? currencyCode,
    ClockPref? clock,
    TimeZoneMode? timeZoneMode,
    WeekStartPref? weekStart,
  }) =>
      AppFormat(
        locale: locale ?? this.locale,
        currencyCode: currencyCode ?? this.currencyCode,
        clock: clock ?? this.clock,
        timeZoneMode: timeZoneMode ?? this.timeZoneMode,
        weekStart: weekStart ?? this.weekStart,
        clockRegion: clockRegion,
      );
}

/// The format locales a member may pick: each UI language paired with
/// the regions that spell its numbers and dates differently. Ordered so
/// the picker groups by language.
///
/// Not every BCP-47 tag on earth — intl ships symbols for these, and a
/// tag it does not know silently falls back to the root locale, which
/// is `en_US` wearing a different name.
const List<String> kFormatLocales = [
  'de_DE', 'de_AT', 'de_CH',
  'en_GB', 'en_US', 'en_CA', 'en_IE', 'en_AU',
  'es_ES', 'es_MX',
  'fr_FR', 'fr_BE', 'fr_CA', 'fr_CH',
  'it_IT', 'it_CH',
  'nl_NL', 'nl_BE', 'pt_PT', 'pl_PL', 'sv_SE', 'da_DK', 'nb_NO', 'fi_FI',
  'cs_CZ', 'hu_HU', 'ro_RO', 'el_GR', 'ja_JP',
];

/// Where `intl` has no pairing of a language with a region, the pairing that
/// reads closest to that region: Spanish in the United States or any
/// Latin-American country keeps the Americas' number and date conventions
/// (`es_MX`), not Spain's. Every other missing pairing falls to the
/// language's home region (its first [kFormatLocales] entry).
const Map<String, String> _closestPairing = {'es': 'es_MX'};

/// The regions (ISO 3166 codes) that take [_closestPairing]'s Spanish: the
/// Americas, where numbers and dates follow Mexico's usage.
const Set<String> _americasRegions = {
  'US', 'CA', 'MX', 'AR', 'CL', 'CO', 'PE', 'VE', 'EC', 'UY', 'PY', 'BO',
  'CR', 'PA', 'DO', 'GT', 'HN', 'NI', 'SV', 'PR', 'CU',
};

/// The one decision of a format locale nobody chose: its LANGUAGE is the
/// language the app is shown in, its REGION is the device's on a personal
/// surface or the business's on a business screen. The pairing is the exact
/// one when [kFormatLocales] has it (`fr` + CA → `fr_CA`, `en` + US →
/// `en_US`), else the closest listed for that region, else the language's
/// home region; a language the list does not know reads `en_GB`. English in
/// a country `intl` has no English pairing for (Switzerland, Poland, Spain …)
/// reads `en_GB`: English month names, a day-first order.
String defaultFormatLocale(String language, String region) {
  final upper = region.toUpperCase();
  final candidate = '${language}_$upper';
  if (kFormatLocales.contains(candidate)) return candidate;
  final closest = _closestPairing[language];
  if (closest != null && _americasRegions.contains(upper)) return closest;
  return kFormatLocales.firstWhere(
    (l) => l.startsWith('${language}_'),
    orElse: () => 'en_GB',
  );
}

/// #3484 — the date shapes the screens use; each names its ICU skeleton
/// (`date` is `yMMMd`: `28 Aug 2026` in en, `28 août 2026` in fr).
enum DateShape {
  day,
  weekday,
  weekdayLong,
  monthShort,
  month,
  monthDay,
  weekdayMonthDay,
  numeric,
  monthYearShort,
  date,
  weekdayDate,
  monthYear,
  longDate,
  fullDate,
}
