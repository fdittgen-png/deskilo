// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of one freelance teacher as the desk walk reads them: her supplier,
// one engagement and no statement yet.
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/providers/session_fee_providers.dart';

import '../helpers/mock_providers.dart';

/// The fees of the walked house, so that the page of a month has a row.
InMemorySessionFees walkedFees() => InMemorySessionFees(
  FeeBooks(
    currency: 'EUR',
    today: () => kTestNow,
    sessions: () => const [],
    engagements: () => [
      PractitionerEngagement(
        id: 'e-emil',
        practitionerId: 'p-emil',
        kind: EngagementKind.contractor,
        validFrom: DateTime(2025),
        supplierId: 'sup-emil',
        supplierName: 'Emil Brandt Pilates',
      ),
    ],
    suppliers: () => const [FeeSupplier(id: 'sup-emil', name: 'Emil Brandt Pilates')],
    practitionerNames: const {'p-emil': 'Emil Brandt'},
    serviceNames: const {},
    bills: InMemoryFeeBills(),
  ),
);
