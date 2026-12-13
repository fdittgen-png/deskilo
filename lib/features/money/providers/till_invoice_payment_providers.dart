// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- the till's way to take the payment of an invoice. Unwired there is none (the Demo and tests that do not name
// one); the app wires the server's (tillInvoicePaymentFromApp, till_wiring.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/till_invoice_payment.dart';

final tillInvoicePaymentPortProvider = Provider<TillInvoicePaymentPort?>((ref) => null);
