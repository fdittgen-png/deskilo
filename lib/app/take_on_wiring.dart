// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person may bring from a file. Customers, suppliers and stock belong to other features, so the feature take_on
// asks a provider that is set here, where all of them are.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/take_on/domain/take_on_kind.dart';
import '../features/take_on/providers/take_on_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'record_rights.dart';

/// The kinds whoever holds [held] may bring from a file in a business with [features], in the order they are brought:
/// those of which the person may make one record by hand. None while the function is off.
List<TakeOnKind> takeOnKindsFor(Set<WorkspaceFeature> features, Set<WorkspacePermission> held) => [
  if (features.contains(WorkspaceFeature.dataTakeOn))
    for (final kind in TakeOnKind.values)
      if (switch (kind) {
        TakeOnKind.customers => mayAddCustomer(features, held),
        TakeOnKind.suppliers => mayAddSupplier(features, held),
        TakeOnKind.items => mayAddItem(features, held),
        TakeOnKind.stock => mayEnterOpeningStock(features, held),
      })
        kind,
];

/// Puts what the person may bring from a file in a scope's overrides (main.dart, the demo container, the test helpers).
final Override takeOnKindsFromApp = takeOnKindsProvider.overrideWith(
  (ref) => takeOnKindsFor(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider)),
);
