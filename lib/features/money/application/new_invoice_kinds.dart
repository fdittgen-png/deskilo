// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which kinds of a new invoice a business can use, decided from its features and from who belongs to it.
import '../../../core/trace/trace_logger.dart';
import '../domain/billing_customer.dart';

/// The two kinds of a new invoice, in the order they are offered.
enum NewInvoiceKind { goodsOrServices, memberMonth }

/// Finds the kinds of a new invoice the open business can use.
class NewInvoiceKinds {
  const NewInvoiceKinds({required this.itemised, required this.others, required this.customers, this.left});

  /// Whether the business writes invoices for goods or services.
  final bool itemised;

  /// Reads who is active in the business besides the person asking; null while the business is not known.
  final Future<Set<String>> Function()? others;

  /// Reads the billing customers; null for whoever may not read them.
  final Future<List<BillingParty>> Function()? customers;

  /// Reads whether somebody who left may still be invoiced for a month; null while the business is not known.
  final Future<bool> Function()? left;

  /// The kinds to offer, never none.
  Future<List<NewInvoiceKind>> read() async => [
    if (itemised) NewInvoiceKind.goodsOrServices,
    if (!itemised || await _billsMonths()) NewInvoiceKind.memberMonth,
  ];

  /// Whether there is a member whose month could be billed: somebody active besides the person asking and the customers
  /// the business only invoices, or somebody who left and still owes a month. When that cannot be read, the bill stays
  /// offered.
  Future<bool> _billsMonths() async {
    final active = others;
    if (active == null) return true;
    try {
      final ids = await active();
      // a member may have a billing identity too, and keeps its months
      final invoiced = {
        for (final party in await customers?.call() ?? const <BillingParty>[])
          if (party.isCustomerOnly) party.subjectId,
      };
      return ids.difference(invoiced).isNotEmpty || (await left?.call() ?? false);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'who can be billed a month could not be read', error: e, stackTrace: st);
      return true;
    }
  }
}
