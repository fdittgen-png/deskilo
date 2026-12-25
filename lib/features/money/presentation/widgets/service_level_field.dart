// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The level of a class: one the business's services use already, none, or a new one. A list that could not be read is said
// with Try again, and the service keeps the level it has.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/listed_name_field.dart';
import '../../domain/service_item.dart';
import '../../domain/service_levels.dart';
import '../../providers/money_providers.dart' show allServicesProvider;

/// The choice of a level, kept in [level]; empty for none.
class ServiceLevelField extends ConsumerWidget {
  const ServiceLevelField({super.key, required this.level});

  final TextEditingController level;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<ServiceItem>>.part(
    value: ref.watch(allServicesProvider),
    onRetry: () => ref.invalidate(allServicesProvider),
    retryKey: const ValueKey('services-levels-retry'),
    data: (services) {
      final l10n = context.l10n;
      return ListedNameField(
        dropdownKey: const ValueKey('services-level'),
        newKey: const ValueKey('services-level-new'),
        label: l10n.servicesLevel,
        controller: level,
        names: levelsInUse(services),
        noneLabel: l10n.serviceLevelNone,
        newLabel: l10n.serviceLevelNew,
        maxLength: ServiceSessionFacts.labelMaxLength,
      );
    },
  );
}
