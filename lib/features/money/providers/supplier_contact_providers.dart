// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518 -- the contacts, the contact roles and the terms of the suppliers of the current business. The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../application/supplier_contact_commands.dart';
import '../data/supabase_supplier_contact_repository.dart';
import '../domain/supplier_contact.dart';
import 'credit_providers.dart' show moneyClientProvider;
import 'recorded_suppliers.dart';
import 'supplier_providers.dart' show shownWithSuppliers;

export '../data/in_memory_supplier_contact_repository.dart' show InMemorySupplierContacts;

/// The repository of the contacts. The Demo overrides it.
final supplierContactRepositoryProvider = Provider<SupplierContactRepository>(
  (ref) => SupabaseSupplierContactRepository(ref.watch(moneyClientProvider)),
);

/// What a person does to the contacts of a supplier, the roles and the terms.
final supplierContactCommandsProvider = Provider<SupplierContactCommands>(
  (ref) => SupplierContactCommands(ref.watch(supplierContactRepositoryProvider)),
);

/// Every role of [workspaceId], active and retired, in the business's order.
final supplierContactRolesProvider = FutureProvider.autoDispose.family<List<SupplierContactRole>, String>(
  (ref, workspaceId) => ref.watch(supplierContactCommandsProvider).roles(workspaceId),
  retry: (_, _) => null,
  name: 'supplierContactRolesProvider',
);

typedef SupplierKey = ({String workspaceId, String supplierId});

/// Every contact of one supplier, active and retired, as the pages show them: invented people while the app is filmed.
final supplierContactsProvider = FutureProvider.autoDispose.family<List<SupplierContact>, SupplierKey>(
  (ref, key) => shownWithSuppliers(
    ref,
    key.workspaceId,
    ref.watch(supplierContactCommandsProvider).contacts(key.workspaceId, key.supplierId),
    (contacts, keys) => [for (final c in contacts) recordingSupplierContact(c, keys)],
  ),
  retry: (_, _) => null,
  name: 'supplierContactsProvider',
);

/// The contacts of one supplier as the server sent them, for what is no page: the address a new order is saved with, a
/// printed order and its mail carry the true person while the app is being filmed too.
final supplierContactsAsSentProvider = FutureProvider.autoDispose.family<List<SupplierContact>, SupplierKey>(
  (ref, key) {
    // not filming, the pages hold the server's own words: nothing is read twice; filming, the true contacts are read
    // again with those of the page
    final read = ref.watch(supplierContactsProvider(key).future);
    if (!ref.watch(recordingPrivacyProvider)) return read;
    read.ignore();
    return ref.watch(supplierContactCommandsProvider).contacts(key.workspaceId, key.supplierId);
  },
  retry: (_, _) => null,
  name: 'supplierContactsAsSentProvider',
);

/// What one supplier agreed once.
final supplierTermsProvider = FutureProvider.autoDispose.family<SupplierTerms, SupplierKey>(
  (ref, key) => ref.watch(supplierContactCommandsProvider).terms(key.workspaceId, key.supplierId),
  retry: (_, _) => null,
  name: 'supplierTermsProvider',
);
