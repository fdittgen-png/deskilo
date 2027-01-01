// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- the tables of the DSFinV-K this app writes, per version: the file, its name in the description, and
// its columns with their kind. Version 3.0 differs from 2.4 where it was published to (see DsfinvkVersion.v30's
// provenance): Z_NR, BON_NR and TSE_ID are text, each line names its TSE transaction (TA_NR), and the billing unit
// (ABRECHNUNGSKREIS) is a column of the receipt header instead of a file of its own.
import 'dsfinvk_version.dart';

/// How a column is written: text in double quotes, a number with [decimals] (whole, an amount, a quantity or the price of
/// one unit), or a local date-time.
enum DsfinvkKind {
  text(null),
  integer(0),
  amount(2),
  quantity(3),
  unitPrice(5),
  dateTime(null);

  const DsfinvkKind(this.decimals);

  /// The decimals of a number: its values are whole numbers of the last one (cents, thousandths). Null for no number.
  final int? decimals;
}

/// A column of a table.
typedef DsfinvkColumn = ({String name, DsfinvkKind kind});

/// A table: its file, its name in the description, and its columns.
typedef DsfinvkTable = ({String file, String name, List<DsfinvkColumn> columns});

DsfinvkColumn _t(String name) => (name: name, kind: DsfinvkKind.text);
DsfinvkColumn _i(String name) => (name: name, kind: DsfinvkKind.integer);
DsfinvkColumn _a(String name) => (name: name, kind: DsfinvkKind.amount);
DsfinvkColumn _q(String name) => (name: name, kind: DsfinvkKind.quantity);
DsfinvkColumn _p(String name) => (name: name, kind: DsfinvkKind.unitPrice);
DsfinvkColumn _d(String name) => (name: name, kind: DsfinvkKind.dateTime);

/// The key every table starts with: the till, when its close was made, and the close's number.
List<DsfinvkColumn> _z(DsfinvkVersion v) => [_t('Z_KASSE_ID'), _d('Z_ERSTELLUNG'), if (v == DsfinvkVersion.v24) _i('Z_NR') else _t('Z_NR')];

/// The receipt's id after the key.
List<DsfinvkColumn> _bon(DsfinvkVersion v) => [..._z(v), _t('BON_ID')];

/// The tables of [v], in the order the index lists them.
List<DsfinvkTable> dsfinvkTables(DsfinvkVersion v) {
  final v24 = v == DsfinvkVersion.v24;
  return [
    // the receipts (Einzelaufzeichnungsmodul)
    (file: 'transactions.csv', name: 'Bonkopf', columns: [
      ..._bon(v), if (v24) _i('BON_NR') else _t('BON_NR'), _t('BON_TYP'), _t('BON_NAME'), _t('TERMINAL_ID'), _t('BON_STORNO'),
      _d('BON_START'), _d('BON_ENDE'), _t('BEDIENER_ID'), _t('BEDIENER_NAME'), _a('UMS_BRUTTO'), _t('KUNDE_NAME'),
      if (!v24) _t('ABRECHNUNGSKREIS'),
    ]),
    if (v24) (file: 'allocation_groups.csv', name: 'Bonkopf_AbrKreis', columns: [..._bon(v), _t('ABRECHNUNGSKREIS')]),
    (file: 'transactions_vat.csv', name: 'Bonkopf_USt', columns: [..._bon(v), _i('UST_SCHLUESSEL'), _a('BON_BRUTTO'), _a('BON_NETTO'), _a('BON_UST')]),
    (file: 'datapayment.csv', name: 'Bonkopf_Zahlarten', columns: [
      ..._bon(v), _t('ZAHLART_TYP'), _t('ZAHLART_NAME'), _t('ZAHLWAEH_CODE'), _a('ZAHLWAEH_BETRAG'), _a('BASISWAEH_BETRAG'),
    ]),
    (file: 'lines.csv', name: 'Bonpos', columns: [
      ..._bon(v), _t('POS_ZEILE'), _t('GUTSCHEIN_NR'), _t('ARTIKELTEXT'), _t('POS_TERMINAL_ID'), _t('GV_TYP'), _t('GV_NAME'),
      _t('INHAUS'), _t('P_STORNO'), _t('AGENTUR_ID'), _t('ART_NR'), _t('GTIN'), _t('WARENGR_ID'), _t('WARENGR'), _q('MENGE'),
      _q('FAKTOR'), _t('EINHEIT'), _p('STK_BR'), if (!v24) _t('TA_NR'),
    ]),
    (file: 'lines_vat.csv', name: 'Bonpos_USt', columns: [
      ..._bon(v), _t('POS_ZEILE'), _i('UST_SCHLUESSEL'), _a('POS_BRUTTO'), _a('POS_NETTO'), _a('POS_UST'),
    ]),
    (file: 'references.csv', name: 'Bon_Referenzen', columns: [
      ..._bon(v), _t('POS_ZEILE'), _t('REF_TYP'), _t('REF_NAME'), _d('REF_DATUM'), _t('REF_Z_KASSE_ID'), _t('REF_Z_NR'), _t('REF_BON_ID'),
    ]),
    (file: 'transactions_tse.csv', name: 'TSE_Transaktionen', columns: [
      ..._bon(v), if (v24) _i('TSE_ID') else _t('TSE_ID'), _i('TSE_TANR'), _d('TSE_TA_START'), _d('TSE_TA_ENDE'), _t('TSE_TA_VORGANGSART'),
      _i('TSE_TA_SIGZ'), _t('TSE_TA_SIG'), _t('TSE_TA_FEHLER'), _t('TSE_VORGANGSDATEN'),
    ]),
    // the master data (Stammdatenmodul)
    (file: 'cashpointclosing.csv', name: 'Stamm_Abschluss', columns: [
      ..._z(v), _d('Z_BUCHUNGSTAG'), _t('TAXONOMIE_VERSION'), _t('Z_START_ID'), _t('Z_ENDE_ID'), _t('NAME'), _t('STRASSE'), _t('PLZ'),
      _t('ORT'), _t('LAND'), _t('STNR'), _t('USTID'), _a('Z_SE_ZAHLUNGEN'), _a('Z_SE_BARZAHLUNGEN'),
    ]),
    (file: 'location.csv', name: 'Stamm_Orte', columns: [
      ..._z(v), _t('LOC_NAME'), _t('LOC_STRASSE'), _t('LOC_PLZ'), _t('LOC_ORT'), _t('LOC_LAND'), _t('LOC_USTID'),
    ]),
    (file: 'cashregister.csv', name: 'Stamm_Kassen', columns: [
      ..._z(v), _t('KASSE_BRAND'), _t('KASSE_MODELL'), _t('KASSE_SERIENNR'), _t('KASSE_SW_BRAND'), _t('KASSE_SW_VERSION'),
      _t('KASSE_BASISWAEH_CODE'), _t('KEINE_UST_ZUORDNUNG'),
    ]),
    (file: 'tse.csv', name: 'Stamm_TSE', columns: [
      ..._z(v), if (v24) _i('TSE_ID') else _t('TSE_ID'), _t('TSE_SERIAL'), _t('TSE_SIG_ALGO'), _t('TSE_ZEITFORMAT'), _t('TSE_PD_ENCODING'),
      _t('TSE_PUBLIC_KEY'), _t('TSE_ZERTIFIKAT_I'), _t('TSE_ZERTIFIKAT_II'),
    ]),
    (file: 'vat.csv', name: 'Stamm_USt', columns: [..._z(v), _i('UST_SCHLUESSEL'), _a('UST_SATZ'), _t('UST_BESCHR')]),
    // the closes (Kassenabschlussmodul)
    (file: 'businesscases.csv', name: 'Z_GV_Typ', columns: [
      ..._z(v), _t('GV_TYP'), _t('GV_NAME'), _t('AGENTUR_ID'), _i('UST_SCHLUESSEL'), _a('Z_UMS_BRUTTO'), _a('Z_UMS_NETTO'), _a('Z_UST'),
    ]),
    (file: 'payment.csv', name: 'Z_Zahlart', columns: [..._z(v), _t('ZAHLART_TYP'), _t('ZAHLART_NAME'), _a('Z_ZAHLART_BETRAG')]),
    (file: 'cash_per_currency.csv', name: 'Z_Waehrungen', columns: [..._z(v), _t('ZAHLART_WAEH'), _a('ZAHLART_BETRAG_WAEH')]),
  ];
}
