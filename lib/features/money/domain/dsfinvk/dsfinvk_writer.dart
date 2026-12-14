// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- one version's files of a DSFinV-K export: each table of the version as CSV (UTF-8, comma, CRLF, a
// header row, text in double quotes, amounts with a decimal point and two decimals, local date-times without an
// offset) and the index.xml that describes them. The same rows give the same bytes: nothing here reads a clock.
import 'dart:convert';

import '../counter_receipt_tse.dart';
import 'dsfinvk_period.dart';
import 'dsfinvk_rows.dart';
import 'dsfinvk_tables.dart';
import 'dsfinvk_version.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// A local date-time as the export writes it (`2026-12-03T15:13:22`).
String dsfinvkDateTime(DateTime wall) =>
    '${wall.year.toString().padLeft(4, '0')}-${_two(wall.month)}-${_two(wall.day)}T${_two(wall.hour)}:${_two(wall.minute)}:${_two(wall.second)}';

/// An amount of minor units with two decimals (`-12.50`).
String dsfinvkAmount(int minor) {
  final sign = minor < 0 ? '-' : '';
  final a = minor.abs();
  return '$sign${a ~/ 100}.${_two(a % 100)}';
}

String _cell(Object? value, DsfinvkKind kind) {
  if (value == null) return '';
  final text = switch (value) {
    final DateTime d => dsfinvkDateTime(d),
    final int minor when kind == DsfinvkKind.amount => dsfinvkAmount(minor),
    _ => '$value',
  };
  return kind == DsfinvkKind.text ? '"${text.replaceAll('"', '""')}"' : text;
}

/// The CSV of [table] with [rows], each a map of column name to value (a missing column is empty).
String dsfinvkCsv(DsfinvkTable table, List<Map<String, Object?>> rows) {
  final b = StringBuffer()..write('${table.columns.map((c) => c.name).join(',')}\r\n');
  for (final row in rows) {
    b.write('${table.columns.map((c) => _cell(row[c.name], c.kind)).join(',')}\r\n');
  }
  return b.toString();
}

/// The index.xml of [v]'s tables.
String dsfinvkIndex(DsfinvkVersion v, String business) {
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
        DsfinvkKind.amount => '<Numeric><Accuracy>2</Accuracy></Numeric>',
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

/// The files of [v] for [bons] of [p]; [wall] reads an instant on the business's clock; [software] names the release.
Map<String, String> dsfinvkFiles(DsfinvkVersion v, DsfinvkPeriod p, List<DsfinvkBon> bons, DateTime Function(DateTime) wall,
    {required String software}) {
  final rows = <String, List<Map<String, Object?>>>{for (final t in dsfinvkTables(v)) t.file: []};
  Map<String, Object?> z(DsfinvkBon b) =>
      {'Z_KASSE_ID': b.till, 'Z_ERSTELLUNG': b.closeAt == null ? null : wall(b.closeAt!), 'Z_NR': v == DsfinvkVersion.v24 ? (int.tryParse(b.closeNo) ?? 0) : b.closeNo};
  final groups = <String, List<DsfinvkBon>>{};
  for (final b in bons) {
    (groups['${b.till}|${b.closeNo}'] ??= []).add(b);
    final key = {...z(b), 'BON_ID': b.id};
    rows['transactions.csv']!.add({...key, 'BON_NR': v == DsfinvkVersion.v24 ? (int.tryParse(b.number.replaceAll(RegExp('[^0-9]'), '')) ?? 0) : b.number,
      'BON_TYP': b.type, 'BON_NAME': '', 'TERMINAL_ID': '', 'BON_STORNO': '0', 'BON_START': wall(b.start), 'BON_ENDE': wall(b.end),
      'UMS_BRUTTO': b.grossMinor, if (v != DsfinvkVersion.v24) 'ABRECHNUNGSKREIS': ''});
    final byKey = <int, ({int g, int n, int t})>{};
    for (final l in b.lines) {
      final s = byKey[l.vatKey] ?? (g: 0, n: 0, t: 0);
      byKey[l.vatKey] = (g: s.g + l.grossMinor, n: s.n + l.netMinor, t: s.t + l.taxMinor);
      rows['lines.csv']!.add({...key, 'POS_ZEILE': '${l.no}', 'ARTIKELTEXT': l.text, 'GV_TYP': l.type, 'INHAUS': '0', 'P_STORNO': '0',
        'MENGE': (num.tryParse(l.quantity) ?? 1) * 100 ~/ 1, 'FAKTOR': 100, 'EINHEIT': l.unit, 'STK_BR': l.grossMinor,
        if (v != DsfinvkVersion.v24) 'TA_NR': '${b.tse?.number ?? ''}'});
      rows['lines_vat.csv']!.add({...key, 'POS_ZEILE': '${l.no}', 'UST_SCHLUESSEL': l.vatKey, 'POS_BRUTTO': l.grossMinor,
        'POS_NETTO': l.netMinor, 'POS_UST': l.taxMinor});
    }
    for (final e in (byKey.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
      rows['transactions_vat.csv']!.add({...key, 'UST_SCHLUESSEL': e.key, 'BON_BRUTTO': e.value.g, 'BON_NETTO': e.value.n, 'BON_UST': e.value.t});
    }
    for (final pay in b.payments) {
      rows['datapayment.csv']!.add({...key, 'ZAHLART_TYP': pay.type, 'ZAHLART_NAME': pay.type, 'ZAHLWAEH_CODE': p.business.currency,
        'ZAHLWAEH_BETRAG': pay.amountMinor, 'BASISWAEH_BETRAG': pay.amountMinor});
    }
    if (b.reference case final ref?) {
      rows['references.csv']!.add({...key, 'REF_TYP': ref.type, 'REF_NAME': ref.name, if (ref.type == 'Transaktion') 'REF_BON_ID': ref.name});
    }
    if (b.tse case final tse?) {
      final process = _processOf(tse);
      rows['transactions_tse.csv']!.add({...key, 'TSE_ID': v == DsfinvkVersion.v24 ? b.tseId : '${b.tseId ?? ''}', 'TSE_TANR': tse.number,
        'TSE_TA_START': b.tse!.timeStart.isEmpty ? null : wall(b.start), 'TSE_TA_ENDE': b.tse!.timeEnd.isEmpty ? null : wall(b.end),
        'TSE_TA_VORGANGSART': process.type, 'TSE_TA_SIGZ': tse.signatureCounter, 'TSE_TA_SIG': tse.signature,
        'TSE_TA_FEHLER': tse.signed ? '' : tse.failure, 'TSE_VORGANGSDATEN': process.data});
    }
  }
  for (final g in groups.values) {
    final first = g.first;
    final key = z(first);
    final pays = <String, int>{};
    final cases = <String, ({int g, int n, int t})>{};
    for (final b in g) {
      for (final pay in b.payments) {
        pays[pay.type] = (pays[pay.type] ?? 0) + pay.amountMinor;
      }
      for (final l in b.lines) {
        final s = cases['${l.type}|${l.vatKey}'] ?? (g: 0, n: 0, t: 0);
        cases['${l.type}|${l.vatKey}'] = (g: s.g + l.grossMinor, n: s.n + l.netMinor, t: s.t + l.taxMinor);
      }
    }
    final b0 = p.business;
    rows['cashpointclosing.csv']!.add({...key, 'Z_BUCHUNGSTAG': first.day, 'TAXONOMIE_VERSION': v.id, 'Z_START_ID': first.id,
      'Z_ENDE_ID': g.last.id, 'NAME': b0.name, 'STRASSE': b0.street, 'PLZ': b0.postalCode, 'ORT': b0.city, 'LAND': b0.country,
      'STNR': '', 'USTID': b0.vatId, 'Z_SE_ZAHLUNGEN': pays.values.fold<int>(0, (s, x) => s + x), 'Z_SE_BARZAHLUNGEN': pays['Bar'] ?? 0});
    rows['location.csv']!.add({...key, 'LOC_NAME': b0.name, 'LOC_STRASSE': b0.street, 'LOC_PLZ': b0.postalCode, 'LOC_ORT': b0.city,
      'LOC_LAND': b0.country, 'LOC_USTID': b0.vatId});
    rows['cashregister.csv']!.add({...key, 'KASSE_BRAND': 'DesKilo', 'KASSE_MODELL': 'DesKilo Kasse', 'KASSE_SERIENNR': first.till,
      'KASSE_SW_BRAND': 'DesKilo', 'KASSE_SW_VERSION': software, 'KASSE_BASISWAEH_CODE': p.business.currency, 'KEINE_UST_ZUORDNUNG': '0'});
    for (final id in {for (final b in g) ?b.tseId}.toList()..sort()) {
      final u = p.units[id - 1];
      rows['tse.csv']!.add({...key, 'TSE_ID': v == DsfinvkVersion.v24 ? id : '$id', 'TSE_SERIAL': u.serial, 'TSE_SIG_ALGO': u.algorithm,
        'TSE_ZEITFORMAT': 'unixTime', 'TSE_PD_ENCODING': 'UTF-8', 'TSE_PUBLIC_KEY': u.publicKey});
    }
    for (final k in {for (final b in g) for (final l in b.lines) l.vatKey}.toList()..sort()) {
      rows['vat.csv']!.add({...key, 'UST_SCHLUESSEL': k, 'UST_SATZ': dsfinvkVatKeys[k]!.rate, 'UST_BESCHR': dsfinvkVatKeys[k]!.name});
    }
    for (final e in (cases.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
      final [type, vat] = e.key.split('|');
      rows['businesscases.csv']!.add({...key, 'GV_TYP': type, 'GV_NAME': type, 'UST_SCHLUESSEL': int.parse(vat),
        'Z_UMS_BRUTTO': e.value.g, 'Z_UMS_NETTO': e.value.n, 'Z_UST': e.value.t});
    }
    for (final e in (pays.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
      rows['payment.csv']!.add({...key, 'ZAHLART_TYP': e.key, 'ZAHLART_NAME': e.key, 'Z_ZAHLART_BETRAG': e.value});
    }
    rows['cash_per_currency.csv']!.add({...key, 'ZAHLART_WAEH': p.business.currency, 'ZAHLART_BETRAG_WAEH': pays['Bar'] ?? 0});
  }
  return {
    for (final t in dsfinvkTables(v)) t.file: dsfinvkCsv(t, rows[t.file]!),
    'index.xml': dsfinvkIndex(v, p.business.name),
  };
}
