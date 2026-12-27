// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refused something about a freelance teacher's fees (DKO18): the reason its detail names. Pure: a detail that
// is no JSON text, or a reason a newer server writes, is read as [SessionFeeRefusalReason.other], never thrown.

/// What the server refuses about a fee rule, a fee statement or the invoice linked to one.
enum SessionFeeRefusalReason {
  ruleUnknown('rule_unknown'),
  engagementUnknown('engagement_unknown'),
  serviceUnknown('service_unknown'),
  supplierUnknown('supplier_unknown'),
  teacherUnknown('teacher_unknown'),
  statementUnknown('statement_unknown'),
  lineUnknown('line_unknown'),
  invoiceUnknown('invoice_unknown'),

  /// Another rule for the same work runs on one of the days.
  ruleOverlap('rule_overlap'),

  /// A confirmed statement was made with the rule, which can only be ended.
  ruleUsed('rule_used'),

  /// An employee or the owner earns no fee.
  engagementNotFreelance('engagement_not_freelance'),
  basis('basis'),
  amount('amount'),

  /// The share is not between nothing and the whole.
  share('share'),
  dates('dates'),
  label('label'),
  lineKind('line_kind'),
  periodMissing('period_missing'),
  periodFuture('period_future'),
  periodRunning('period_running'),
  supplierWithoutTeacher('supplier_without_teacher'),
  supplierArchived('supplier_archived'),
  statementConfirmed('statement_confirmed'),

  /// Sessions of the period are not closed yet, or have no engagement or no rule.
  toSettle('to_settle'),
  negativeTotal('negative_total'),

  /// Another open statement already corrects the same session.
  correctedElsewhere('corrected_elsewhere'),
  nothingToCorrect('nothing_to_correct'),
  invoiceOtherSupplier('invoice_other_supplier'),
  invoiceNotLive('invoice_not_live'),
  invoiceLinked('invoice_linked'),
  invoiceCurrency('invoice_currency'),
  invoicePaid('invoice_paid'),

  /// The approved bill of the statement is an invoice already.
  documentApproved('document_approved'),

  /// The bill made from the statement is approved, and the invoice would change what is booked or be owed beside it.
  approvedWithoutTax('approved_without_tax'),
  approvedOtherAmount('approved_other_amount'),
  twoPayables('two_payables'),

  /// The invoice would withdraw an approved bill, which only somebody who may approve expenses does.
  withdrawalRight('withdrawal_right'),

  /// What a confirmed statement does is neither writing the bill nor waiting for the invoice.
  onConfirm('on_confirm'),

  /// A reason this app does not know.
  other('');

  const SessionFeeRefusalReason(this.wire);

  /// The reason the server's [details] name.
  factory SessionFeeRefusalReason.of(String? details) {
    final wire = RegExp(r'"reason":\s*"(\w+)"')
        .firstMatch(details ?? '')
        ?.group(1);
    return values.where((r) => r.wire == wire).firstOrNull ?? other;
  }

  /// The reason as the server writes it.
  final String wire;
}
