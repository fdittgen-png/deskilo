// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where it is read which rentals are on an invoice and which still wait for one.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_rental_charge_repository.dart';
import '../domain/rental_charges.dart';
import 'credit_providers.dart';

/// Where the rentals' charges are read.
final rentalChargeRepositoryProvider = Provider<RentalChargeRepository>(
  (ref) => SupabaseRentalChargeRepository(ref.watch(moneyClientProvider)),
);
