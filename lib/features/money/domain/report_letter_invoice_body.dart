// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The body of the invoice, the proforma and the credit note in the standard letter, with the pieces the other letters
// share: the lines stated before tax, the names of the tax and of the total, the balance and the legal mentions. It says
// what the shipped bands of the invoice say, in the same words.
import 'report_letter_strings.dart';

/// The body of an invoice, a proforma or a credit note headed by [title]: what it is and its days, the invoice it
/// corrects, the customer's numbers and references, the lines, the taxes, what remains to pay and the legal mentions.
String letterInvoiceBody(LetterStrings s, String title) => '''
    <text style="heading">{% if credit_note %}${letterText(s.creditNote)}{% elsif proforma %}${letterText(s.proforma)}{% elsif deposit_invoice %}${letterText(s.depositInvoice)}{% elsif final_invoice %}${letterText(s.finalInvoice)}{% else %}$title{% endif %} {{ number }}</text>
    ${_correctedLine(s)}
    <text style="small">${letterText(s.issuedOn)} {{ issued }}{% if issued_by != "" %} · {{ issued_by }}{% endif %}</text>
    {% if due_date != "" %}<text style="small">${letterText(s.dueOn)} {{ due_date }}</text>{% endif %}
    {% if usage_sites != "" %}<text style="small">${letterText(s.sites)} {{ usage_sites }}</text>{% endif %}
    {% if period != "" %}<text style="small">${letterText(s.supplied)}</text>{% endif %}
    {% if client_vat_id != "" %}<text style="small">${letterText(s.vatNumber)}: {{ client_vat_id }}</text>{% endif %}{% if client_member_number != "" %}<text style="small">${letterText(s.memberNumber)}: {{ client_member_number }}</text>{% endif %}
    {% if client_legal_id != "" %}<text style="small">{{ client_legal_id }}</text>{% endif %}
    {% if purchase_order != "" %}<text style="small">${letterText(s.orderRef)} {{ purchase_order }}</text>{% endif %}
    {% if buyer_reference != "" %}<text style="small">${letterText(s.serviceRef)} {{ buyer_reference }}</text>{% endif %}${letterDeliveryTermLine(s)}
    <spacer size="4mm"/>
${letterNetLines(s, invoice: true)}
    <rule/>
    <columns>
      <column>
        {% if exemption_reason != "" %}<text style="small">{{ exemption_reason }}</text>{% endif %}
      </column>
      <column>
        <table>
          <col w="60%"/><col w="40%" align="right"/>
          {% if has_vat %}<row><cell>${letterText(s.net)}</cell><cell>{{ net_total }}</cell></row>
          <row><cell>${letterText(s.vat)}</cell><cell>{{ vat_total }}</cell></row>{% endif %}
          {% if taken_off != nil and taken_off != "" %}<row><cell>${letterGrossTotal(s)}</cell><cell>{{ charges }}</cell></row>
          <row><cell>${letterText(s.paymentsLabel)}</cell><cell>{{ taken_off }}</cell></row>{% endif %}
          ${_invoiceBalance(s)}
        </table>
      </column>
    </columns>
    {% if payment_code == true %}<columns><column>{% endif %}{% if has_vat %}
    <spacer size="4mm"/>
    <table>
      <col w="30%"/><col w="35%" align="right"/><col w="35%" align="right"/>
      <row bold="true"><cell></cell><cell>${letterText(s.net)}</cell><cell>${letterText(s.vat)}</cell></row>
      {% for v in vat %}<row><cell>${letterTaxName(s)}</cell><cell>{{ v.net }}</cell><cell>{{ v.amount }}</cell></row>{% endfor %}
    </table>
    {% endif %}
$letterMentions{% if payment_code == true %}</column><column><spacer size="4mm"/><image name="payment_code"/></column></columns>{% endif %}''';

/// Under the title: the invoice a credit note corrects and its day where that is known, else the number a corrected
/// document replaces. Nothing on any other invoice.
String _correctedLine(LetterStrings s) =>
    '{% if corrected_number != nil and corrected_number != "" %}'
    '<text>{% if corrected_issued != "" %}${letterText(s.correctsOf)}{% else %}${letterText(s.corrects)}{% endif %}</text>'
    '{% elsif replaces != "" %}<text style="small">${letterText(s.replaces)} {{ replaces }}</text>{% endif %}';

/// The table of lines with every price before tax, as its headings say where the lines carry VAT. An [invoice] has the
/// rate of each line beside it, and the number of the invoice a group of lines was regrouped from above the first of
/// them; a quote states its taxes under the lines alone.
String letterNetLines(LetterStrings s, {required bool invoice}) {
  final unit = _netHeading(s.unitNet, s.unitPrice);
  final amount = _netHeading(s.lineNet, s.total);
  // an invoice's amount has the tax in it, a quote's has not: each names its own field for the amount before tax
  final net = invoice ? 'line.net' : 'line.amount';
  const plainColumns = '<col w="55%"/><col w="10%" align="right"/><col w="17%" align="right"/><col w="18%" align="right"/>';
  const ratedColumns = '<col w="42%"/><col w="10%" align="right"/><col w="18%" align="right"/><col w="12%" align="right"/><col w="18%" align="right"/>';
  final columns = invoice ? '{% if vat_lines %}$ratedColumns{% else %}$plainColumns{% endif %}' : plainColumns;
  /// [cell] in the column of the rates, which only the lines of an invoice with VAT have.
  String rate(String cell) => invoice ? '{% if vat_lines %}<cell>$cell</cell>{% endif %}' : '';
  final group = !invoice
      ? ''
      : '{% if line.group != nil and line.group != "" %}<row><cell>{{ line.group }}</cell><cell></cell><cell></cell>${rate('')}<cell></cell></row>{% endif %}';
  return '''
    <table>
      $columns
      <row bold="true"><cell>${letterText(s.description)}</cell><cell>${letterText(s.qty)}</cell><cell>$unit</cell>${rate(letterText(s.vat))}<cell>$amount</cell></row>
      {% for line in lines %}$group
      <row><cell>{% if line.no != nil and line.no != "" %}{{ line.no }} {% endif %}{{ line.label }}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %}</cell><cell>{{ line.qty }}</cell><cell>{{ line.unit_net }}</cell>${rate('{{ line.vat_rate }}')}<cell>{{ $net }}</cell></row>
      {% endfor %}
    </table>''';
}

/// The heading of a column of prices: [beforeTax] where the lines carry VAT, else [plain].
String _netHeading(String beforeTax, String plain) =>
    '{% if vat_lines %}${letterText(beforeTax)}{% else %}${letterText(plain)}{% endif %}';

/// The name of the total: with its VAT, or the total alone where the lines carry none.
String letterGrossTotal(LetterStrings s) => _netHeading(s.totalGross, s.total);

/// The name of the tax `v` of a loop over the taxes: its own where it has one, as a province's tax does, else the word
/// for VAT and the rate.
String letterTaxName(LetterStrings s) => '{% if v.caption != nil %}{{ v.caption }}{% else %}${letterText(s.vat)} {{ v.rate }}{% endif %}';

/// The bottom rows of an invoice: its total and what remains of it. Under lines of money the total is what they leave,
/// the balance.
String _invoiceBalance(LetterStrings s) {
  final total = '{% if taken_off != nil and taken_off != "" %}${letterText(s.balance)}{% else %}${letterGrossTotal(s)}{% endif %}';
  return _balanceRows(s, total: total, due: total);
}

/// The bottom rows of a letter that asks for an amount: the total as the balance [due], or, once something was paid or
/// credited, the [total], what was credited and paid, and the bold remainder.
String letterBalanceRows(LetterStrings s, {required String total, required String due}) =>
    _balanceRows(s, total: letterText(total), due: letterText(due));

/// [letterBalanceRows] with the two names already written for the layout.
String _balanceRows(LetterStrings s, {required String total, required String due}) =>
    '{% if remaining_to_pay != "" %}'
    '<row><cell>$total</cell><cell>{{ total }}</cell></row>'
    '{% if credited != "" %}<row><cell>${letterText(s.credited)}</cell><cell>{{ credited }}</cell></row>{% endif %}'
    '{% if paid_so_far != "" %}<row><cell>${letterText(s.paidSoFar)}</cell><cell>{{ paid_so_far }}</cell></row>{% endif %}'
    '<row bold="true"><cell>${letterText(s.remaining)}</cell><cell>{{ remaining_to_pay }}</cell></row>'
    '{% else %}<row bold="true"><cell>$due</cell><cell>{{ total }}</cell></row>{% endif %}';

/// The line of the delivery term, in a quote, an order and an invoice alike. Nothing where the document names none.
String letterDeliveryTermLine(LetterStrings s) =>
    '{% if delivery_term != nil and delivery_term != "" %}<text style="small">${letterText(s.deliveryTerm)} {{ delivery_term }}</text>{% endif %}';

/// The legal mentions and payment clauses under an invoice and a reminder, each where the business states it.
const letterMentions = '''
    <spacer size="6mm"/>
    {% if vat_exigibility_mention != "" %}<text style="small">{{ vat_exigibility_mention }}</text>{% endif %}
    {% if payment_terms != "" %}<text style="small">{{ payment_terms }}</text>{% endif %}
    {% if escompte != "" %}<text style="small">{{ escompte }}</text>{% endif %}
    {% if late_penalty != "" %}<text style="small">{{ late_penalty }}</text>{% endif %}
    {% if recovery_indemnity != "" %}<text style="small">{{ recovery_indemnity }}</text>{% endif %}''';
