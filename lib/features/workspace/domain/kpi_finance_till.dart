// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a till sold and took in, beside the figures made of invoices.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'kpi_contract.dart' show exactMinor;

/// The till beside the invoices: [salesMinor] with the corrections already
/// taken off, and the money it took in for its sales. An invoice paid at the
/// till is not in it; that money is collected on the invoice.
typedef FinanceTillKpi = ({int salesMinor, int correctionsMinor, int sales, int receivedMinor});

/// The till's figures in the answer [r]; null where there are none or one of
/// them could not travel exactly.
FinanceTillKpi? financeTillFrom(JsonReader r) => switch ((
  exactMinor(r.raw('till_sales_minor')),
  exactMinor(r.raw('till_corrections_minor')),
  exactMinor(r.raw('till_received_minor')),
)) {
  (final sales?, final corrections?, final received?) => (
    salesMinor: sales,
    correctionsMinor: corrections,
    sales: r.integer('till_sales'),
    receivedMinor: received,
  ),
  _ => null,
};
