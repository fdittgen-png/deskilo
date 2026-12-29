// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/supplier_told_commands.dart';
import '../data/supabase_supplier_told_repository.dart';
import '../domain/supplier_told.dart';
import 'credit_providers.dart';

/// What suppliers are told of the invoices they send by a link.
final supplierToldRepositoryProvider = Provider<SupplierToldRepository>(
  (ref) => SupabaseSupplierToldRepository(ref.watch(moneyClientProvider)),
);

/// Setting what a supplier is told, and refusing an invoice in the knowledge of it.
final supplierToldCommandProvider = Provider<SupplierToldCommands>(
  (ref) => SupplierToldCommands(ref.watch(supplierToldRepositoryProvider)),
);
