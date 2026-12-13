// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects door a scope answers itself (the Demo's, in memory), composed
// where the app is assembled: the scope hands its door, the app knows the
// projects and Money providers it needs.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/domain/purchase.dart';
import '../features/money/domain/standalone_invoice.dart';
import '../features/money/providers/purchase_providers.dart';
import '../features/money/providers/standalone_invoice_providers.dart';
import '../features/projects/providers/project_providers.dart';

/// Overrides the projects door with [door], given Money's sales and
/// purchase commands, read when the door needs them.
List<Override> projectsDoorFromApp(
  ProjectCommand Function(
    StandaloneInvoiceCommands Function() sales,
    PurchaseRepository Function() purchases,
  )
  door,
) => [
  projectCommandProvider.overrideWith(
    (ref) => door(
      () => ref.read(standaloneInvoiceCommandsProvider),
      () => ref.read(purchaseRepositoryProvider),
    ),
  ),
];
