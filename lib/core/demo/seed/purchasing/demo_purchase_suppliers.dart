// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the people the demo space buys from: its landlord, cleaner, telecom, roaster, bank, energy supplier and
// the lessor of the rented annex room.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

/// The people the demo space buys from.
///
/// #4746 -- a getter over the const list, not a bare const: a library holding only a const value has no executable
/// line, so coverage writes no record for it and its country codes read as never loaded by any test.
List<Supplier> get demoPurchaseSuppliers => const [
  Supplier(
    id: 'demo-supplier-landlord',
    number: '1',
    name: 'SCI Les Remparts',
    taxIdEntered: 'FR 40 303 265 045',
    taxIdentifier: 'FR40303265045',
    street: '4 rue de la Foire',
    postalCode: '34120',
    city: 'Pézenas',
    countryCode: 'FR',
    contact: 'gestion@remparts.example',
    bankRevision: 1,
  ),
  Supplier(
    id: 'demo-supplier-cleaning',
    number: '2',
    name: 'Net & Clair SARL',
    taxIdEntered: 'FR 12 345 678 901',
    taxIdentifier: 'FR12345678901',
    street: '12 avenue de Verdun',
    postalCode: '34500',
    city: 'Béziers',
    countryCode: 'FR',
    bankRevision: 1,
  ),
  Supplier(
    id: 'demo-supplier-telecom',
    number: '3',
    name: 'Opale Télécom',
    taxIdEntered: 'FR 98 765 432 109',
    taxIdentifier: 'FR98765432109',
    city: 'Montpellier',
    countryCode: 'FR',
  ),
  Supplier(
    id: 'demo-supplier-coffee',
    number: '4',
    name: 'Torréfacteur du Midi',
    city: 'Sète',
    countryCode: 'FR',
  ),
  Supplier(
    id: 'demo-supplier-bank',
    number: '6',
    name: 'Crédit Méridional',
    city: 'Béziers',
    countryCode: 'FR',
  ),
  Supplier(
    id: 'demo-supplier-energy',
    number: '5',
    name: 'Énergie du Languedoc',
    taxIdEntered: 'FR 55 123 456 789',
    taxIdentifier: 'FR55123456789',
    city: 'Montpellier',
    countryCode: 'FR',
  ),
  // The lessor of the rented annex room (demo_room_seed.dart).
  Supplier(
    id: 'demo-supplier-immo',
    number: '7',
    name: 'Immobilière du Midi',
    city: 'Pézenas',
    countryCode: 'FR',
  ),
];
