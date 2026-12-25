// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../../workspace/providers/workspace_providers.dart' show memberNamesProvider;

/// Reads the names the projects show in workspace [workspaceId] again after one of the reads failed: the customers', the
/// suppliers' and the leads'.
void readProjectNamesAgain(WidgetRef ref, String workspaceId) {
  ref
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(suppliersProvider(workspaceId))
    ..invalidate(memberNamesProvider);
}
