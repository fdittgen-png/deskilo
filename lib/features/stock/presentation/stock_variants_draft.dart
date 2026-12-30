// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is typed of the sizes and colours of an item: which values it comes in, and the list of their combinations with a
// tick, a price and a code each. It only holds and checks them; the list is drawn by StockVariantsTable.
import 'package:flutter/widgets.dart' show TextEditingController;

import '../../../core/i18n/app_format.dart';
import '../../../core/scan/gs1.dart' show gtinValid, nextGtin;
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_item_more.dart';
import '../application/stock_reads.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_refusal.dart';
import '../domain/stock_variants.dart';
import 'stock_config_text.dart';
import 'stock_variant_row.dart';

export 'stock_variant_row.dart';

/// The two columns of the list that can be filled and pasted.
enum VariantColumn { price, code }

/// What became of a pasted text: how many lines were [taken], the lines beyond the end of the list, how many lines of the
/// list got nothing, and whether there were more than two columns.
typedef VariantsPasted = ({int taken, List<String> left, int without, bool wider});

/// The variants of one item while they are typed in the form for goods, which saves them.
class VariantsDraft {
  /// Starts from the [variants] that are stored: the values in use are chosen, and what is missing among them is not ticked.
  VariantsDraft(this.commands, this.workspaceId, this.dimensions, List<StockVariant> variants, this.format, {this.itemPrice}) {
    _take(variants);
  }

  /// The name under which a mistake of the whole list stands.
  static const field = 'variants';

  /// The most variants one item can have: the server takes no more in one saving.
  static const max = 500;

  /// How many lines are drawn at first, and how many more with each press: hundreds of fields at once are slow to draw.
  static const step = 50;

  final AppFormat format;
  final StockConfigCommands commands;
  final String workspaceId;
  List<StockDimension> dimensions;

  /// The price of the item as it is typed: what a line without a price of its own costs.
  final String Function()? itemPrice;

  /// The chosen values, by dimension.
  final Map<String, Set<String>> _chosen = {};

  /// Every line that was ever shown, by its values: one that comes back has what was typed in it.
  final Map<String, VariantRow> _known = {};

  /// The lines of the list: the combinations of the chosen values, then stored ones that are none of these.
  List<VariantRow> rows = [];

  /// How many combinations the chosen values have when they are too many to be listed; null when they are not.
  int? tooMany;

  /// Whether the person chose or let go a value since the stored variants were read.
  bool _chose = false;

  /// How many lines are drawn.
  int shown = step;

  /// The dimensions a new variant can be made of.
  Iterable<StockDimension> get active => dimensions.where((d) => d.active);

  /// How many combinations are ticked.
  int get ticked => rows.where((r) => r.active).length;

  /// Whether [value] of [dimension] is chosen.
  bool isChosen(String dimension, String value) => _chosen[dimension]?.contains(value) ?? false;

  /// The values of [dimension] to choose from: those in use, and one that is chosen although it no longer is.
  Iterable<StockDimensionValue> valuesOf(StockDimension dimension) =>
      dimension.values.where((v) => v.id != null && (v.active || isChosen(dimension.id, v.id!)));

  void _take(List<StockVariant> stored) {
    _chosen.clear();
    _chose = false;
    final inUse = stored.where((v) => v.active);
    for (final v in inUse.isEmpty ? stored : inUse) {
      for (final e in v.values.entries) {
        (_chosen[e.key] ??= {}).add(e.value);
      }
    }
    for (final v in stored) {
      _known[variantKey(v)] = VariantRow(format: format, values: v.values, active: v.active, stored: v);
    }
    _list(ticked: stored.isEmpty);
  }

  /// Chooses [value] of [dimension] or lets it go. Its new combinations are ticked. A stored variant with it is ticked as it
  /// was stored once all its values are chosen, and not before; every other line keeps the tick it has, also one set by hand.
  void choose(String dimension, String value, {required bool on}) {
    final values = _chosen[dimension] ??= {};
    on ? values.add(value) : values.remove(value);
    _chose = true;
    for (final r in _known.values) {
      if (r.stored case final stored? when r.values[dimension] == value) {
        r.active = stored.active && r.values.entries.every((e) => isChosen(e.key, e.value));
      }
    }
    _list(ticked: true);
  }

  /// Makes the list from the chosen values; a combination that was never shown starts [ticked] or not.
  void _list({required bool ticked}) {
    final by = [
      for (final d in dimensions)
        if (_chosen[d.id] case final chosen? when chosen.isNotEmpty) (d.id, [for (final v in d.values) if (chosen.contains(v.id)) v.id!]),
    ].where((d) => d.$2.isNotEmpty).toList();
    final stored = _known.entries.where((e) => e.value.stored != null);
    final count = by.isEmpty ? 0 : by.fold(1, (n, d) => n * d.$2.length);
    // counted before a single one is made: ten values in each of six dimensions would be a million
    if (count > max) {
      // an item that was stored with a few of many combinations opens with these, and can be saved as it is
      tooMany = _chose ? count : null;
      rows = [for (final e in stored) e.value];
      return;
    }
    var combinations = <Map<String, String>>[if (by.isNotEmpty) {}];
    for (final (id, values) in by) {
      combinations = [for (final c in combinations) for (final v in values) {...c, id: v}];
    }
    final listed = <String, VariantRow>{};
    for (final values in combinations) {
      final key = variantKey(StockVariant(id: null, values: values, priceCents: null, active: true, label: ''));
      listed[key] = _known[key] ??= VariantRow(format: format, values: values, active: ticked);
    }
    for (final e in stored) {
      listed[e.key] ??= e.value;
    }
    rows = [...listed.values];
    tooMany = rows.length > max ? rows.length : null;
  }

  /// What the combination [row] is called, as "Red · M".
  String nameOf(VariantRow row) => [
    for (final d in dimensions)
      if (row.values[d.id] case final value?) d.values.where((v) => v.id == value).firstOrNull?.label ?? '–',
  ].join(' · ');

  /// Reads the dimensions again, after they were changed on their own page.
  Future<void> readDimensions() async {
    dimensions = await guardRead(
      domain: 'stock',
      message: 'the dimensions could not be read again',
      read: () => StockReads(commands).dimensions(workspaceId),
      fallback: (_) => dimensions,
    );
    _list(ticked: true);
  }

  /// Gives the ticked lines without an entry in [column] the one of the first line that has one; a code is counted up from
  /// line to line, because no two may have the same. Answers how many lines were filled.
  int fill(VariantColumn column) {
    final lines = rows.where((r) => r.active).toList();
    final from = lines.indexWhere((r) => _cell(r, column).text.trim().isNotEmpty);
    if (from < 0) return 0;
    var text = _cell(lines[from], column).text.trim();
    final taken = {for (final r in rows) r.codeText};
    var filled = 0;
    for (final r in lines.skip(from + 1)) {
      if (_cell(r, column).text.trim().isNotEmpty) continue;
      if (column == VariantColumn.code) {
        do {
          text = _next(text);
        } while (taken.contains(text));
      }
      _cell(r, column).text = text;
      filled++;
    }
    return filled;
  }

  /// The code after [code]: of a GTIN the next one; else its number at the end one higher, as wide as it was, and without a
  /// number a 2 behind it.
  static String _next(String code) {
    // the last GTIN of its length has no next one of the same kind: what follows is a code of the business
    if (gtinValid(code)) return nextGtin(code) ?? '$code-2';
    final digits = RegExp(r'\d+$').firstMatch(code)?.group(0);
    if (digits == null) return '$code-2';
    return code.substring(0, code.length - digits.length) + (BigInt.parse(digits) + BigInt.one).toString().padLeft(digits.length, '0');
  }

  TextEditingController _cell(VariantRow row, VariantColumn column) => column == VariantColumn.price ? row.price : row.code;

  /// Writes the lines of [text], as a spreadsheet copies them, into the ticked lines from the first on, or from the line
  /// [from] on where the person pasted into its field: one column into [column], two as price and code. What cannot be read
  /// stays as it is and is named at its line by [validate].
  VariantsPasted paste(String text, VariantColumn column, {VariantRow? from}) {
    final pasted = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    // a spreadsheet ends the last line as well
    while (pasted.isNotEmpty && pasted.last.trim().isEmpty) {
      pasted.removeLast();
    }
    final cells = [for (final l in pasted) l.split('\t')];
    final both = cells.any((c) => c.length > 1);
    final lines = [for (final r in from == null ? rows : rows.skip(rows.indexOf(from))) if (r.active || identical(r, from)) r];
    final taken = pasted.length < lines.length ? pasted.length : lines.length;
    for (var i = 0; i < taken; i++) {
      if (both) {
        lines[i].price.text = cells[i].first.trim();
        if (cells[i].length > 1) lines[i].code.text = cells[i][1].trim();
      } else {
        _cell(lines[i], column).text = cells[i].first.trim();
      }
    }
    return (taken: taken, left: pasted.sublist(taken), without: pasted.isEmpty ? 0 : lines.length - taken, wider: cells.any((c) => c.length > 2));
  }

  /// The lines a save sends: every stored one, ticked or not, and the new ones that are ticked.
  List<VariantRow> get _sent => [for (final r in rows) if (r.id != null || r.active) r];

  /// The mistakes of the list, each under its field; the lines they are in are drawn.
  FieldErrors validate(AppLocalizations l10n) {
    if (tooMany case final count?) return {field: l10n.stockVariantsTooMany(format.number(count), format.number(max))};
    if (active.isNotEmpty && _sent.isEmpty) return {field: l10n.stockVariantsNone};
    final errors = <String, String>{};
    final seen = <String>{};
    for (final (i, r) in rows.indexed) {
      if (r.id == null && !r.active) continue;
      if (r.priceProblem case final problem?) errors['variants[$i].price_cents'] = amountInputProblemText(l10n, problem, currency: format.currencyCode);
      for (final c in r.codes) {
        if (!_readable.hasMatch(c.code)) {
          errors['variants[$i].code'] = stockRefusalText(l10n, StockRefusal.codeMalformed);
        } else if (!seen.add(c.code)) {
          errors['variants[$i].code'] = stockRefusalText(l10n, StockRefusal.codeDuplicate);
        }
      }
    }
    for (final at in errors.keys) {
      _show(at);
    }
    return errors;
  }

  /// What a code may look like, as the server takes it.
  static final _readable = RegExp(r'^[0-9A-Za-z._/-]{1,64}$');

  /// What a refusal calls the two columns, and what their fields are called here; all else is said of the whole line.
  static const _columnOf = {'price_cents': 'price_cents', 'codes': 'code'};

  static final _line = RegExp(r'^variants\[(\d+)\]\.(\w+)');

  /// Draws as many lines as it takes to see the one of [field].
  void _show(String field) {
    final i = int.parse(_line.firstMatch(field)!.group(1)!);
    if (i >= shown) shown = i + 1;
  }

  /// The place in the list of the [field] a refusal names by the lines that were sent; null when it is none of them.
  String? placeOf(String field) {
    final at = _line.firstMatch(field);
    final row = at == null ? null : _sent.elementAtOrNull(int.parse(at.group(1)!));
    if (row == null) return null;
    final place = 'variants[${rows.indexOf(row)}].${_columnOf[at!.group(2)] ?? 'values'}';
    _show(place);
    return place;
  }

  /// Puts the [stored] variants in the place of what was typed.
  void takeRows(List<StockVariant> stored) {
    dispose();
    _known.clear();
    _take(stored);
  }

  /// The variants as they are typed.
  List<StockVariant> get variants => [for (final r in _sent) r.variant];

  /// Lets go of the fields of every line.
  void dispose() {
    for (final r in _known.values) {
      r.dispose();
    }
  }
}
