// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #874 — the DEFAULT positioned layouts every person-facing document
// renders with when the owner designed none: the letter standard
// (docs/AGENT_RULES.md, the window-envelope contract) — letterhead at
// 20/20 mm, recipient at 110/45 mm inside the 85 × 40 mm aperture, the
// identification block resuming at 90 mm, a footer on every page, a
// continuation strip on pages 2+. Pure Dart: the CLI prints them too;
// the app passes its localized [LetterStrings].
import 'package:deskilo_document_model/paper.dart';

import 'address_window.dart';
import 'invoice_pdf_template.dart';
import 'report_kind.dart';
import 'report_letter_invoice_body.dart';
import 'report_letter_strings.dart';
import 'report_order_heading.dart';
import 'report_till_layouts.dart';

export 'report_letter_strings.dart';

/// The kinds a person receives — the ones the standard binds.
bool isPersonFacingKind(String kindId) =>
    const {'invoice', 'proforma', 'statement', 'agreement', 'payments', 'usage', 'status',
        'purchase_order', 'quote', 'order', 'delivery_note'}
        .contains(kindId) ||
    RegExp(r'^r\d+$').hasMatch(kindId);

/// Whether the standard letter carries a complete body of its own for [kindId], with the document's reference, dates and
/// addresses. The letter of any other kind is a frame, filled with the body of the shipped bands.
bool letterHasOwnBody(String kindId) =>
    const {'invoice', 'proforma', 'purchase_order', 'quote', 'order', 'delivery_note'}.contains(kindId);

/// The layout a document renders with: the owner's positioned design
/// for the kind wins; a kind the owner designed as BANDS keeps them;
/// otherwise — with the letter standard on and a person-facing kind —
/// the default positioned layout; a till document (#4481) resolves as
/// [resolveTillLayoutXml] on the 80 mm roll; null keeps the built-in
/// bands.
String? resolveLayoutXml({
  required InvoicePdfTemplate template,
  required String kindId,
  required bool letterStandard,
  bool bandsDesigned = false,
  LetterStrings strings = const LetterStrings(),
  String countryCode = 'FR',
}) {
  if (isTillReportKind(kindId)) return resolveTillLayoutXml(template, kindId, bandsDesigned: bandsDesigned);
  final designed = template.layoutFor(kindId);
  if (designed != null) return designed;
  if (letterStandard && !bandsDesigned && isPersonFacingKind(kindId)) {
    return defaultLetterLayoutXml(kindId, strings,
        window: template.addressWindow ?? addressWindowForCountry(countryCode));
  }
  return null;
}

/// #4481 -- the layout of the till's document [kindId]: the owner's positioned design wins; a kind the owner designed
/// as BANDS keeps them (null); otherwise the default layout of [roll].
String? resolveTillLayoutXml(InvoicePdfTemplate template, String kindId,
        {Paper roll = Paper.roll80, bool bandsDesigned = false}) =>
    template.layoutFor(kindId) ?? (bandsDesigned ? null : defaultTillLayoutXml(kindId, paper: roll));

/// The default positioned layout of [kindId] (the reminders share one
/// body, the level printed from the data).
///
/// The columns of a layout are equally wide. The footer has two, the seller and the account, so that an account number
/// stands on one line; the number of the document follows the name of the seller.
String defaultLetterLayoutXml(String kindId, LetterStrings s,
    {AddressWindow window = AddressWindow.right}) {
  final kind = reportKindById(kindId, reminderLevels: kMaxReminderLevels);
  final level = switch (kind?.slot) {
    ReportReminderSlot(:final level) => level,
    _ => 0,
  };
  final title = letterText(_letterTitle(kindId, s, level));
  final issuedOn = letterText(s.issuedOn);
  final dueOn = letterText(s.dueOn);
  final description = letterText(s.description);
  final colQty = letterText(s.qty);
  final colUnit = letterText(s.unitPrice);
  final colTotal = letterText(s.total);
  final payments = letterText(s.paymentsLabel);
  final balance = letterText(s.balance);
  final regards = letterText(s.regards);
  final records = letterText(s.records);
  final recipientWindow = switch (window) {
    AddressWindow.right => 'fr',
    AddressWindow.left => 'din',
    AddressWindow.off => 'off',
  };

  final linesTable = '''
    <table>
      <col w="55%"/>
      <col w="10%" align="right"/>
      <col w="17%" align="right"/>
      <col w="18%" align="right"/>
      <row bold="true"><cell>$description</cell><cell>$colQty</cell><cell>$colUnit</cell><cell>$colTotal</cell></row>
      {% for line in lines %}
      <row><cell>{% if line.no != nil and line.no != "" %}{{ line.no }} {% endif %}{{ line.label }}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %}${_lineDays(kindId, s)}</cell><cell>{{ line.qty }}</cell><cell>{{ line.unit_price }}${_listPriceBeside(kindId, s)}</cell><cell>{{ line.amount }}</cell></row>${_orderArticleRow(kindId, s)}
      {% endfor %}
    </table>''';
  const simpleLines = '''
    <table>
      <col w="70%"/>
      <col w="30%" align="right"/>
      {% for line in lines %}
      <row><cell>{{ line.label }}</cell><cell>{{ line.amount }}</cell></row>
      {% endfor %}
    </table>''';
  final body = switch (kindId) {
    'invoice' || 'proforma' => letterInvoiceBody(s, title),
    'statement' => '''
    <text style="heading">$title — {{ period }}</text>
    <text style="small">$issuedOn {{ issued }}</text>
    {% if due_date != "" %}<text style="small">$dueOn {{ due_date }}</text>{% endif %}
    <spacer size="4mm"/>
$simpleLines
    <rule/>
    <table>
      <col w="70%"/><col w="30%" align="right"/>
      <row><cell>$payments</cell><cell>{{ payments }}</cell></row>
      <row bold="true"><cell>$balance</cell><cell>{{ total }}</cell></row>
    </table>''',
    'agreement' => _agreementBody(s, title, regards),
    'payments' => '''
    <text style="heading">$title — {{ period }}</text>
    <text style="small">{{ member }} · {{ issued }}</text>
    <spacer size="4mm"/>
$simpleLines
    <rule/>
    <table>
      <col w="70%"/><col w="30%" align="right"/>
      <row bold="true"><cell>$payments</cell><cell>{{ payments }}</cell></row>
    </table>''',
    // #3307 — the order the space sends its supplier, at the supplier's
    // address in the window.
    'purchase_order' || 'quote' || 'order' || 'delivery_note' => _salesBody(kindId, s, title, linesTable),
    'status' => '''
    <text style="heading">$title — {{ status_from }} – {{ status_to }}</text>
    <text style="small">{{ workspace }} · {{ issued }}</text>
    <spacer size="4mm"/>
$simpleLines
    <rule/>
    <table>
      <col w="70%"/><col w="30%" align="right"/>
      <row bold="true"><cell>${letterText(s.statusNet)}</cell><cell>{{ status_net }}</cell></row>
    </table>
    <spacer size="4mm"/>
    <table>
      <col w="15%"/><col w="45%"/><col w="20%" align="right"/><col w="20%" align="right"/>
      {% for m in status_members %}
      <row><cell>{{ m.number }}</cell><cell>{{ m.name }} ({{ m.pct }} %)</cell><cell>{{ m.invoiced }}</cell><cell>{{ m.paid }}</cell></row>
      {% endfor %}
    </table>''',
    'usage' => '''
    <text style="heading">$title — {{ period }}</text>
    <text style="small">{{ member }} · {{ issued }}</text>
    <spacer size="4mm"/>
$simpleLines
    {% if usage_overage != "" %}<text style="small">{{ usage_overage }}</text>{% endif %}
    <spacer size="4mm"/>
    <text style="subheading">$records</text>
    <table>
      <col w="40%"/><col w="35%"/><col w="25%" align="right"/>
      {% for r in usage_records %}
      <row><cell>{{ r.date }}</cell><cell>{{ r.space }}</cell><cell>{{ r.counted }}</cell></row>
      {% endfor %}
    </table>''',
    _ => '''
    <text style="heading">$title — {{ number }}</text>
    <text style="small">{{ reminder_date }} · {{ days_open_text }}</text>
    {% if due_date != nil and due_date != "" %}<text style="small">$dueOn {{ due_date }}{% if days_late_text != nil and days_late_text != "" %} · {{ days_late_text }}{% endif %}</text>{% endif %}
    {% if new_deadline != nil and new_deadline != "" %}<text style="small">${letterText(s.newDeadline)}</text>{% endif %}
    <spacer size="4mm"/>
$linesTable
    <rule/>
    <table>
      <col w="70%"/><col w="30%" align="right"/>
      ${letterBalanceRows(s, total: s.invoiceTotal, due: s.balance)}
    </table>
$letterMentions''',
  };

  return '''<report-layout version="1" page="A4" margin="20mm" margin-top="8mm" margin-bottom="8mm">

  <header height="25mm">
    <image name="logo" x="0" y="0" h="12mm" fit="contain"/>
    <text x="0" y="13mm" style="heading">{{ workspace }}</text>
    <text x="0" y="20mm" style="small">{% if seller_legal_form != "" %}{{ seller_legal_form }} · {% endif %}{{ workspace_address }}{% if site_name != "" %} · {{ site_name }}{% endif %}</text>
  </header>

  <continuation height="8mm">
    <text style="small">{{ workspace }} · $title {{ number }}</text>
    <rule/>
  </continuation>

  <recipient window="$recipientWindow"/>

  <body y="90mm">
$body
  </body>

  <footer height="30mm">
    <rule/>
    {% if special_mentions != "" %}<text style="small">{{ special_mentions }}</text>{% endif %}{% if insurance != "" %}<text style="small">{{ insurance }}</text>{% endif %}
    <columns>
      <column>
        <text style="small">{{ workspace }}{% if number != "" %} · {{ number }}{% endif %}</text>
        <text style="small">{{ workspace_address }}</text>
        {% if seller_vat_id != "" %}<text style="small">${letterText(s.vatNumber)}: {{ seller_vat_id }}</text>{% endif %}
        {% if seller_registration != "" %}<text style="small">{{ seller_registration }}</text>{% endif %}
      </column>
      <column>
        {% if credit_note != true %}{% if iban != "" %}<text style="small">IBAN {{ iban }}</text>{% endif %}
        {% if bic != "" %}<text style="small">BIC {{ bic }}</text>{% endif %}{% if invoice_reference != "" %}<text style="small">${letterText(s.paymentReference)} {{ invoice_reference }}</text>{% endif %}
        {% if account_holder != "" %}<text style="small">{{ account_holder }}</text>{% endif %}{% endif %}
      </column>
    </columns>
  </footer>

</report-layout>
''';
}

/// The body of a member's prices: the title the document names itself, the day and the tax, the three groups and the deal
/// that has not begun yet.
String _agreementBody(LetterStrings s, String title, String regards) => '''
    <text style="heading">$title</text>
    <text style="small">{{ member }} · {{ issued }}</text>
    {% if terms_from != "" %}<text style="small">{{ terms_from }}</text>{% endif %}
    {% if price_basis != "" %}<text style="small">{{ price_basis }}</text>{% endif %}
    {% if terms_discount != "" %}<text style="small">{{ terms_discount }}</text>{% endif %}
${_priceGroup(s.everyMonth, 'monthly_prices')}
${_priceGroup(s.onlyWhenUsed, 'use_prices')}
${_priceGroup(s.included, 'included_items')}
    {% if next_terms != "" %}<spacer size="4mm"/><text>{{ next_terms }}</text>{% endif %}
    <spacer size="6mm"/>
    <text>$regards</text>
    <text>{{ issued_by }}</text>''';

/// One group of a member's prices under its [heading]: each row of [list] with its unit and its amount; a group without a
/// row leaves its heading out.
String _priceGroup(String heading, String list) => '''
    {% for row in $list %}{% if forloop.first %}<spacer size="4mm"/>
    <text style="subheading">${letterText(heading)}</text>
    <table>
      <col w="130mm"/><col w="40mm" align="right"/>{% endif %}
      <row><cell>{{ row.label }}{% if row.when != "" %} · {{ row.when }}{% endif %}</cell><cell>{{ row.amount }}</cell></row>
      {% if forloop.last %}</table>{% endif %}{% endfor %}''';

/// The title of the letter [kindId] (a reminder names its [level]).
String _letterTitle(String kindId, LetterStrings s, int level) =>
    switch (kindId) {
      'invoice' => s.invoice,
      'proforma' => s.proforma,
      'statement' => s.statement,
      // a member's prices name themselves: an agreement, or a price overview while nothing is agreed
      'agreement' => '{{ document_title }}',
      'payments' => s.payments,
      'usage' => s.usage,
      'status' => s.status,
      'purchase_order' => s.purchaseOrder,
      'quote' => s.quote,
      'order' => s.order,
      'delivery_note' => s.deliveryNote,
      _ => '${s.reminder} $level',
    };

/// The body of the document a business sends before or after trading: a
/// purchase order to a supplier, a quote to a customer, the note that goes with goods delivered.
String _salesBody(String kindId, LetterStrings s, String title, String lines) => switch (kindId) {
  'quote' => _quoteBody(s, title),
  'order' => _orderBody(s, orderHeading(title), lines), // #4623
  'delivery_note' => _deliveryNoteBody(s, title), // #4561
  _ => _purchaseOrderBody(s, title, lines),
};

/// Beside the unit price of an order's line: the list price it was reduced from, with the percentage taken off it.
/// Nothing in any other kind, whose lines have no such fact.
String _listPriceBeside(String kindId, LetterStrings s) => kindId != 'order'
    ? ''
    : '{% if line.list_price != nil and line.list_price != "" %} (${letterText(s.listPrice)} {{ line.list_price }}'
    '{% if line.discount != "" %}, −{{ line.discount }}{% endif %}){% endif %}';

/// After the label of an order's line: the day it is wanted by and the day it ships, where the order's own days do not
/// stand for them. Nothing in any other kind, whose lines have no such days.
String _lineDays(String kindId, LetterStrings s) => kindId != 'order'
    ? ''
    : '{% if line.wanted != nil and line.wanted != "" %} · ${letterText(s.wantedBy)} {{ line.wanted }}{% endif %}'
    '{% if line.shipped != nil and line.shipped != "" %} · ${letterText(s.shipsOn)} {{ line.shipped }}{% endif %}';

/// Under the line of an order or a note, in a table of [columns]: the customer's own code for the article. Nothing where it
/// has none.
String _yourArticleRow(LetterStrings s, {required int columns}) =>
    '{% if line.your_article != nil and line.your_article != "" %}'
    '<row><cell>${letterText(s.yourArticle)} {{ line.your_article }}</cell>${'<cell></cell>' * (columns - 1)}</row>{% endif %}';

/// The customer's own code under a line of an order. Nothing in any other kind that shares the table of lines.
String _orderArticleRow(String kindId, LetterStrings s) => kindId == 'order' ? _yourArticleRow(s, columns: 4) : '';

/// The two columns of a totals table: the label and its amount.
const _valueColumns = '''
      <col w="70%"/><col w="30%" align="right"/>''';

/// #4166 — the body of a quote: its reference (never an invoice number), its
/// date and validity, the customer's own references, the lines, the net, the
/// VAT per rate, the total, the notes and the regards.
String _quoteBody(LetterStrings s, String title) =>
    '''
    <text style="heading">$title {{ number }}</text>
    <text style="small">${letterText(s.issuedOn)} {{ issued }} · ${letterText(s.validUntil)} {{ valid_until }}</text>
    {% if purchase_order != "" %}<text style="small">${letterText(s.orderRef)} {{ purchase_order }}</text>{% endif %}
    {% if buyer_reference != "" %}<text style="small">${letterText(s.serviceRef)} {{ buyer_reference }}</text>{% endif %}
    ${letterDeliveryTermLine(s)}
    <spacer size="4mm"/>
${letterNetLines(s, invoice: false)}
    <rule/>
    <table>
$_valueColumns
      {% if has_vat %}<row><cell>${letterText(s.net)}</cell><cell>{{ net_total }}</cell></row>
      {% for v in vat %}<row><cell>${letterTaxName(s)}</cell><cell>{{ v.amount }}</cell></row>{% endfor %}{% endif %}
      <row bold="true"><cell>${letterGrossTotal(s)}</cell><cell>{{ total }}</cell></row>
    </table>
    {% if exemption_reason != "" %}<text style="small">{{ exemption_reason }}</text>{% endif %}
    {% if note != "" %}<spacer size="4mm"/><text>{{ note }}</text>{% endif %}
$_quotePaymentClauses
    <spacer size="6mm"/>
    <text>${letterText(s.regards)}</text>
    <text>{{ issued_by }}</text>''';

/// #4623 — the body of an order confirmation: its reference, the day it was taken, the day it is wanted by and the day
/// it ships, the customer's own reference and the quote it came from, the discount on the order, the lines, the net, the
/// VAT per rate, the total, the notes, the payment clauses of the terms it names and the regards.
String _orderBody(LetterStrings s, String title, String linesTable) =>
    '''
    <text style="heading">$title {{ number }}</text>
    <text style="small">${letterText(s.orderedOn)} {{ ordered }}{% if wanted != "" %} · ${letterText(s.wantedBy)} {{ wanted }}{% endif %}{% if shipped != "" %} · ${letterText(s.shipsOn)} {{ shipped }}{% endif %}</text>
    {% if purchase_order != "" %}<text style="small">${letterText(s.orderRef)} {{ purchase_order }}</text>{% endif %}
    {% if origin_quote != "" %}<text style="small">${letterText(s.fromQuote)} {{ origin_quote }}</text>{% endif %}
    {% if order_discount != nil and order_discount != "" %}<text style="small">${letterText(s.orderDiscount)} {{ order_discount }}</text>{% endif %}
    {% if handover != nil and handover != "" %}<text style="small">{{ handover }}</text>{% endif %}
    {% if ship_to != nil and ship_to != "" %}<text style="small">{{ ship_to }}</text>{% endif %}
    ${letterDeliveryTermLine(s)}
    <spacer size="4mm"/>
$linesTable
    <rule/>
    <table>
$_valueColumns
      <row><cell>${letterText(s.net)}</cell><cell>{{ net_total }}</cell></row>
      {% if has_vat %}{% for v in vat %}<row><cell>${letterText(s.vat)} {{ v.rate }}</cell><cell>{{ v.amount }}</cell></row>{% endfor %}{% endif %}
      <row bold="true"><cell>${letterText(s.total)}</cell><cell>{{ total }}</cell></row>
    </table>
    {% if note != "" %}<spacer size="4mm"/><text>{{ note }}</text>{% endif %}
$_quotePaymentClauses
    <spacer size="6mm"/>
    <text>${letterText(s.regards)}</text>
    <text>{{ issued_by }}</text>''';

/// #4715 -- the payment clauses of the terms the quote names, else the customer's, as an invoice prints them.
const _quotePaymentClauses = '''
    {% if payment_terms != "" %}<spacer size="4mm"/><text style="small">{{ payment_terms }}</text>{% endif %}
    {% if escompte != "" %}<text style="small">{{ escompte }}</text>{% endif %}
    {% if late_penalty != "" %}<text style="small">{{ late_penalty }}</text>{% endif %}
    {% if recovery_indemnity != "" %}<text style="small">{{ recovery_indemnity }}</text>{% endif %}''';

/// #4561 — the body of a delivery note: when the goods left and the document they were sold on, each line with what
/// this delivery took and what is left of it, and the regards. No price: the note goes with the goods.
String _deliveryNoteBody(LetterStrings s, String title) =>
    '''
    <text style="heading">$title</text>
    <text style="small">${letterText(s.deliveredOn)} {{ delivered }} · ${letterText(s.deliveredFor)} {{ source }}</text>
    {% if purchase_order != "" %}<text style="small">${letterText(s.orderRef)} {{ purchase_order }}</text>{% endif %}
    {% if ship_to != nil and ship_to != "" %}<text style="small">{{ ship_to }}</text>{% endif %}
    {% if carrier != nil and carrier != "" %}<text style="small">{{ carrier }}</text>{% endif %}
    {% if tracking_code != nil and tracking_code != "" %}<text style="small">{{ tracking_code }}</text>{% endif %}
    <spacer size="4mm"/>
    <table>
      <col w="102mm"/><col w="34mm" align="right"/><col w="34mm" align="right"/>
      <row bold="true"><cell>${letterText(s.description)}</cell><cell>${letterText(s.qty)}</cell><cell>${letterText(s.left)}</cell></row>
      {% for line in lines %}<row><cell>{{ line.label }}</cell><cell>{{ line.qty }}</cell><cell>{{ line.left }}</cell></row>${_yourArticleRow(s, columns: 3)}{% if line.tracked != nil and line.tracked != "" %}<row><cell>{{ line.tracked }}</cell><cell></cell><cell></cell></row>{% endif %}{% endfor %}
    </table>
    <spacer size="6mm"/>
    <text>${letterText(s.regards)}</text>
    <text>{{ issued_by }}</text>''';

/// #3307 — the body of the purchase order: its number and dates, the
/// lines, the totals, the note and the regards.
String _purchaseOrderBody(LetterStrings s, String title, String linesTable) =>
    '''
    <text style="heading">$title {{ number }}</text>
    <text style="small">${letterText(s.issuedOn)} {{ issued }}</text>
    {% if expected_on != "" %}<text style="small">${letterText(s.expectedOn)} {{ expected_on }}</text>{% endif %}
    <spacer size="4mm"/>
$linesTable
    <rule/>
    <table>
$_valueColumns
      {% if net_total != "" %}<row><cell>${letterText(s.net)}</cell><cell>{{ net_total }}</cell></row>{% endif %}
      {% if has_vat %}<row><cell>${letterText(s.vat)}</cell><cell>{{ vat_total }}</cell></row>{% endif %}
      <row bold="true"><cell>${letterText(s.total)}</cell><cell>{{ total }}</cell></row>
    </table>
    {% if note != "" %}<spacer size="4mm"/><text>{{ note }}</text>{% endif %}
    <spacer size="6mm"/>
    <text>${letterText(s.regards)}</text>
    <text>{{ issued_by }}</text>''';
