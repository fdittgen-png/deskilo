// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- one version's files of a DSFinV-K export: each table of the version as CSV (UTF-8, comma, CRLF, a
// header row, text in double quotes, numbers with a decimal point and the decimals of their column, local date-times
// without an offset) and the index.xml that describes them. The same rows give the same bytes: nothing here reads a clock.
//
// #5855 -- a line's quantity (MENGE) has three decimals and its price of one unit with VAT (STK_BR) five (DSFinV-K 2.4,
// 3.1.1; the published changes of 3.0 leave both alone). A discount on the line is in the price; what is given back has
// the minus in the quantity and a price above zero (4.2.4, 4.2.5).
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, exactQuantityScale, hhmmss, isoDay;
import 'package:meta/meta.dart' show visibleForTesting;

import '../counter_receipt_tse.dart';
import 'dsfinvk_period.dart';
import 'dsfinvk_rows.dart';
import 'dsfinvk_tables.dart';
import 'dsfinvk_version.dart';

/// A local date-time as the export writes it (`2026-12-03T15:13:22`).
String dsfinvkDateTime(DateTime wall) => '${isoDay(wall)}T${hhmmss(wall)}';

/// [value] units of the last of [decimals] decimals as a number: -1250 with two is `-12.50`.
@visibleForTesting
String dsfinvkNumber(int value, int decimals) {
  final digits = value.abs().toString().padLeft(decimals + 1, '0');
  final point = digits.length - decimals;
  return '${value < 0 ? '-' : ''}${digits.substring(0, point)}.${digits.substring(point)}';
}

/// What was sold on a line as the export writes it, each number in units of the last decimal of its column: the quantity,
/// and the price of one unit, so that the two multiplied are [grossMinor]. Money given back is a negative quantity at the
/// price it was charged.
({int quantity, int price}) _soldAt(ExactQuantity quantity, int grossMinor) {
  BigInt tens(int power) => BigInt.from(10).pow(power);
  BigInt nearest(BigInt n, BigInt d) => (n * BigInt.two + d) ~/ (d * BigInt.two);
  final inQuantity = DsfinvkKind.quantity.decimals!;
  final rounded = nearest(quantity.micro.abs(), tens(exactQuantityScale - inQuantity));
  final sold = rounded == BigInt.zero ? BigInt.one : rounded;
  final minus = grossMinor == 0 ? quantity.isNegative : grossMinor < 0;
  final gross = BigInt.from(grossMinor.abs()) * tens(DsfinvkKind.unitPrice.decimals! - DsfinvkKind.amount.decimals!);
  return (quantity: minus ? -sold.toInt() : sold.toInt(), price: nearest(gross * tens(inQuantity), sold).toInt());
}

String _cell(Object? value, DsfinvkKind kind) {
  if (value == null) return '';
  final text = switch (value) {
    final DateTime d => dsfinvkDateTime(d),
    final int number when (kind.decimals ?? 0) > 0 => dsfinvkNumber(number, kind.decimals!),
    _ => '$value',
  };
  return kind == DsfinvkKind.text ? '"${text.replaceAll('"', '""')}"' : text;
}

/// The CSV of [table] with [rows], each a map of column name to value (a missing column is empty).
String _csv(DsfinvkTable table, List<Map<String, Object?>> rows) {
  final b = StringBuffer()..write('${table.columns.map((c) => c.name).join(',')}\r\n');
  for (final row in rows) {
    b.write('${table.columns.map((c) => _cell(row[c.name], c.kind)).join(',')}\r\n');
  }
  return b.toString();
}

/// The index.xml of [v]'s tables.
String _index(DsfinvkVersion v, String business) {
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s);
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8"?>\r\n')
    ..write('<!DOCTYPE DataSet SYSTEM "gdpdu-01-09-2004.dtd">\r\n')
    ..write('<DataSet>\r\n  <Version>1.0</Version>\r\n')
    ..write('  <DataSupplier><Name>${esc(business)}</Name><Location></Location><Comment>DSFinV-K ${v.id}</Comment></DataSupplier>\r\n')
    ..write('  <Media>\r\n    <Name>DSFinV-K ${v.id}</Name>\r\n');
  for (final t in dsfinvkTables(v)) {
    b.write('    <Table>\r\n      <URL>${t.file}</URL>\r\n      <Name>${t.name}</Name>\r\n      <UTF8/>\r\n'
        '      <DecimalSymbol>.</DecimalSymbol>\r\n      <DigitGroupingSymbol>,</DigitGroupingSymbol>\r\n'
        '      <VariableLength>\r\n        <ColumnDelimiter>,</ColumnDelimiter>\r\n        <RecordDelimiter>&#13;&#10;</RecordDelimiter>\r\n'
        '        <TextEncapsulator>"</TextEncapsulator>\r\n');
    for (final c in t.columns) {
      final kind = switch (c.kind) {
        DsfinvkKind.text => '<AlphaNumeric/>',
        DsfinvkKind.integer => '<Numeric/>',
        DsfinvkKind.amount || DsfinvkKind.quantity || DsfinvkKind.unitPrice =>
          '<Numeric><Accuracy>${c.kind.decimals}</Accuracy></Numeric>',
        DsfinvkKind.dateTime => '<Date><Format>YYYY-MM-DD"T"hh:mm:ss</Format></Date>',
      };
      b.write('        <VariableColumn><Name>${c.name}</Name>$kind</VariableColumn>\r\n');
    }
    b.write('      </VariableLength>\r\n    </Table>\r\n');
  }
  b.write('  </Media>\r\n</DataSet>\r\n');
  return b.toString();
}

/// The process type and the process data the TSE signed, read from its QR code (BSI TR-03153 / DSFinV-K Anhang: the
/// third and fourth fields); empty where the TSE gave none.
({String type, String data}) _processOf(CounterReceiptTse? tse) {
  final f = (tse?.qrCodeData ?? '').split(';');
  return f.length > 3 ? (type: f[2], data: f[3]) : (type: '', data: '');
}

/// The rows of one export part, table by table, and how it reads a version's key fields.
class _Part {
  _Part(this.v, this.p, this.wall) : rows = {for (final t in dsfinvkTables(v)) t.file: []};

  final DsfinvkVersion v;
  final DsfinvkPeriod p;
  final DateTime Function(DateTime) wall;
  final Map<String, List<Map<String, Object?>>> rows;

  bool get v24 => v == DsfinvkVersion.v24;

  void add(String file, Map<String, Object?> row) => rows[file]!.add(row);

  /// A number of 2.4, text from 3.0 on (Z_NR, BON_NR, TSE_ID).
  Object? numberOrText(int? number, String text) => v24 ? number : text;

  Map<String, Object?> z(DsfinvkBon b) => {
    'Z_KASSE_ID': b.till,
    'Z_ERSTELLUNG': b.closeAt == null ? null : wall(b.closeAt!),
    'Z_NR': numberOrText(int.tryParse(b.closeNo) ?? 0, b.closeNo),
  };
}

/// What a group of lines sums to: gross, net and tax.
typedef _Sum = ({int g, int n, int t});

_Sum _plus(_Sum? s, DsfinvkPos l) => (g: (s?.g ?? 0) + l.grossMinor, n: (s?.n ?? 0) + l.netMinor, t: (s?.t ?? 0) + l.taxMinor);

List<MapEntry<K, V>> _sorted<K extends Comparable<Object>, V>(Map<K, V> m) => m.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

/// The receipt header, its lines and their VAT, its VAT by key.
void _receiptRows(_Part part, DsfinvkBon b, Map<String, Object?> key) {
  part.add('transactions.csv', {...key, 'BON_NR': part.numberOrText(int.tryParse(b.number.replaceAll(RegExp('[^0-9]'), '')) ?? 0, b.number),
    'BON_TYP': b.type, 'BON_NAME': '', 'TERMINAL_ID': '', 'BON_STORNO': '0', 'BON_START': part.wall(b.start), 'BON_ENDE': part.wall(b.end),
    'UMS_BRUTTO': b.grossMinor, if (!part.v24) 'ABRECHNUNGSKREIS': ''});
  final byKey = <int, _Sum>{};
  for (final l in b.lines) {
    byKey[l.vatKey] = _plus(byKey[l.vatKey], l);
    final sold = _soldAt(l.quantity, l.grossMinor);
    part
      ..add('lines.csv', {...key, 'POS_ZEILE': '${l.no}', 'ARTIKELTEXT': l.text, 'GV_TYP': l.type, 'INHAUS': '0', 'P_STORNO': '0',
        'MENGE': sold.quantity, 'FAKTOR': 1000, 'EINHEIT': l.unit, 'STK_BR': sold.price,
        if (!part.v24) 'TA_NR': '${b.tse?.number ?? ''}'})
      ..add('lines_vat.csv', {...key, 'POS_ZEILE': '${l.no}', 'UST_SCHLUESSEL': l.vatKey, 'POS_BRUTTO': l.grossMinor,
        'POS_NETTO': l.netMinor, 'POS_UST': l.taxMinor});
  }
  for (final e in _sorted(byKey)) {
    part.add('transactions_vat.csv', {...key, 'UST_SCHLUESSEL': e.key, 'BON_BRUTTO': e.value.g, 'BON_NETTO': e.value.n, 'BON_UST': e.value.t});
  }
}

/// The payments, the reference and the TSE transaction of a receipt.
void _receiptMoneyRows(_Part part, DsfinvkBon b, Map<String, Object?> key) {
  for (final pay in b.payments) {
    part.add('datapayment.csv', {...key, 'ZAHLART_TYP': pay.type, 'ZAHLART_NAME': pay.type, 'ZAHLWAEH_CODE': part.p.business.currency,
      'ZAHLWAEH_BETRAG': pay.amountMinor, 'BASISWAEH_BETRAG': pay.amountMinor});
  }
  if (b.reference case final ref?) {
    part.add('references.csv', {...key, 'REF_TYP': ref.type, 'REF_NAME': ref.name, if (ref.type == 'Transaktion') 'REF_BON_ID': ref.name});
  }
  if (b.tse case final tse?) {
    final process = _processOf(tse);
    part.add('transactions_tse.csv', {...key, 'TSE_ID': part.numberOrText(b.tseId, '${b.tseId ?? ''}'), 'TSE_TANR': tse.number,
      'TSE_TA_START': tse.timeStart.isEmpty ? null : part.wall(b.start), 'TSE_TA_ENDE': tse.timeEnd.isEmpty ? null : part.wall(b.end),
      'TSE_TA_VORGANGSART': process.type, 'TSE_TA_SIGZ': tse.signatureCounter, 'TSE_TA_SIG': tse.signature,
      'TSE_TA_FEHLER': tse.signed ? '' : tse.failure, 'TSE_VORGANGSDATEN': process.data});
  }
}

/// The master data of one close of one till: the close, the place, the till, its TSEs and its VAT keys.
void _masterRows(_Part part, List<DsfinvkBon> g, Map<String, int> pays, String software) {
  final first = g.first;
  final key = part.z(first);
  final b0 = part.p.business;
  part
    ..add('cashpointclosing.csv', {...key, 'Z_BUCHUNGSTAG': first.day, 'TAXONOMIE_VERSION': part.v.id, 'Z_START_ID': first.id,
      'Z_ENDE_ID': g.last.id, 'NAME': b0.name, 'STRASSE': b0.street, 'PLZ': b0.postalCode, 'ORT': b0.city, 'LAND': b0.country,
      'STNR': '', 'USTID': b0.vatId, 'Z_SE_ZAHLUNGEN': pays.values.fold<int>(0, (s, x) => s + x), 'Z_SE_BARZAHLUNGEN': pays['Bar'] ?? 0})
    ..add('location.csv', {...key, 'LOC_NAME': b0.name, 'LOC_STRASSE': b0.street, 'LOC_PLZ': b0.postalCode, 'LOC_ORT': b0.city,
      'LOC_LAND': b0.country, 'LOC_USTID': b0.vatId})
    ..add('cashregister.csv', {...key, 'KASSE_BRAND': 'DesKilo', 'KASSE_MODELL': 'DesKilo Kasse', 'KASSE_SERIENNR': first.till,
      'KASSE_SW_BRAND': 'DesKilo', 'KASSE_SW_VERSION': software, 'KASSE_BASISWAEH_CODE': b0.currency, 'KEINE_UST_ZUORDNUNG': '0'});
  for (final id in {for (final b in g) ?b.tseId}.toList()..sort()) {
    final u = part.p.units[id - 1];
    part.add('tse.csv', {...key, 'TSE_ID': part.numberOrText(id, '$id'), 'TSE_SERIAL': u.serial, 'TSE_SIG_ALGO': u.algorithm,
      'TSE_ZEITFORMAT': 'unixTime', 'TSE_PD_ENCODING': 'UTF-8', 'TSE_PUBLIC_KEY': u.publicKey});
  }
  for (final k in {for (final b in g) for (final l in b.lines) l.vatKey}.toList()..sort()) {
    part.add('vat.csv', {...key, 'UST_SCHLUESSEL': k, 'UST_SATZ': dsfinvkVatKeys[k]!.rate, 'UST_BESCHR': dsfinvkVatKeys[k]!.name});
  }
}

/// The close of one till: its business cases by VAT key, its payments, its cash per currency.
void _closeRows(_Part part, List<DsfinvkBon> g, String software) {
  final key = part.z(g.first);
  final pays = <String, int>{};
  final cases = <String, _Sum>{};
  for (final b in g) {
    for (final pay in b.payments) {
      pays[pay.type] = (pays[pay.type] ?? 0) + pay.amountMinor;
    }
    for (final l in b.lines) {
      cases['${l.type}|${l.vatKey}'] = _plus(cases['${l.type}|${l.vatKey}'], l);
    }
  }
  _masterRows(part, g, pays, software);
  for (final e in _sorted(cases)) {
    final [type, vat] = e.key.split('|');
    part.add('businesscases.csv', {...key, 'GV_TYP': type, 'GV_NAME': type, 'UST_SCHLUESSEL': int.parse(vat),
      'Z_UMS_BRUTTO': e.value.g, 'Z_UMS_NETTO': e.value.n, 'Z_UST': e.value.t});
  }
  for (final e in _sorted(pays)) {
    part.add('payment.csv', {...key, 'ZAHLART_TYP': e.key, 'ZAHLART_NAME': e.key, 'Z_ZAHLART_BETRAG': e.value});
  }
  part.add('cash_per_currency.csv', {...key, 'ZAHLART_WAEH': part.p.business.currency, 'ZAHLART_BETRAG_WAEH': pays['Bar'] ?? 0});
}

/// The files of [v] for [bons] of [p]; [wall] reads an instant on the business's clock; [software] names the release.
Map<String, String> dsfinvkFiles(DsfinvkVersion v, DsfinvkPeriod p, List<DsfinvkBon> bons, DateTime Function(DateTime) wall,
    {required String software}) {
  final part = _Part(v, p, wall);
  final groups = <String, List<DsfinvkBon>>{};
  for (final b in bons) {
    (groups['${b.till}|${b.closeNo}'] ??= []).add(b);
    final key = {...part.z(b), 'BON_ID': b.id};
    _receiptRows(part, b, key);
    _receiptMoneyRows(part, b, key);
  }
  for (final g in groups.values) {
    _closeRows(part, g, software);
  }
  return {
    for (final t in dsfinvkTables(v)) t.file: _csv(t, part.rows[t.file]!),
    'index.xml': _index(v, p.business.name),
  };
}
