// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4547 -- the Services screen lists the services of the catalogue: the items whose stock is not managed. The products
// (stock managed) are listed under Stock; the till and the invoice composer read the whole catalogue as before.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/service_item.dart';
import 'money_providers.dart';

/// The services of the business, deactivated ones included: the full catalogue without its products.
final serviceCatalogueProvider = Provider.autoDispose<AsyncValue<List<ServiceItem>>>(
  (ref) => ref.watch(allServicesProvider).whenData((items) => [for (final s in items) if (s.kind == ItemKind.service) s]),
);
