// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a service says about itself in its form: its name, its price, its description and how long it takes, each with
// the note about a value somebody else changed meanwhile.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/moved_values.dart';
import '../../application/save_service.dart';
import '../../domain/service_item.dart';
import '../../providers/credit_providers.dart' show spaceChargesVatProvider, spaceCurrencyProvider;
import '../vat_price_label.dart';

/// The duration typed into the field: null when blank, else the minutes;
/// [isMinutes] is false when it is not a whole number (its range is the
/// domain's: serviceProblems).
({int? minutes, bool isMinutes}) typedServiceDuration(String text) {
  final t = text.trim();
  if (t.isEmpty) return (minutes: null, isMinutes: true);
  final n = int.tryParse(t);
  return (minutes: n, isMinutes: n != null);
}

/// The fields of a service's own words; each problem stands under its own field.
class ServiceOwnWordsFields extends ConsumerWidget {
  const ServiceOwnWordsFields({
    super.key,
    required this.name,
    required this.price,
    required this.description,
    required this.duration,
    required this.problems,
    required this.isNew,
  });

  final TextEditingController name;
  final TextEditingController price;
  final TextEditingController description;
  final TextEditingController duration;
  final Set<ServiceProblem> problems;

  /// A new service starts in its name.
  final bool isNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MovedValuePlace(
          columns: const {'name'},
          child: AppTextField(
            key: const ValueKey('services-name'),
            controller: name,
            label: l10n.servicesName,
            error: problems.contains(ServiceProblem.name) ? l10n.fieldProblemRequired : null,
            autofocus: isNew,
            maxLength: ServiceLimits.nameMaxLength,
          ),
        ),
        const FormGap(),
        MovedValuePlace(
          columns: const {'price_cents'},
          child: AppAmountField(
            key: const ValueKey('services-price'),
            controller: price,
            label: l10n.servicesPrice,
            error: problems.contains(ServiceProblem.price) ? l10n.fieldProblemNotANumber : null,
            // The business's own currency, named as the package form names it; nothing stands there while it is unread.
            currency: ref.watch(spaceCurrencyProvider) ?? '',
            allowNegative: false,
            // #537 — kill the net-or-gross ambiguity at the input.
            helper: priceVatHint(l10n, chargesVat: ref.watch(spaceChargesVatProvider)),
          ),
        ),
        const FormGap(),
        MovedValuePlace(
          columns: const {'description'},
          child: AppTextField(
            key: const ValueKey('services-description'),
            controller: description,
            label: l10n.servicesDescription,
            maxLines: 3,
            maxLength: ServiceLimits.descriptionMaxLength,
          ),
        ),
        const FormGap(),
        MovedValuePlace(
          columns: const {'duration_minutes'},
          child: AppTextField(
            key: const ValueKey('services-duration'),
            controller: duration,
            label: l10n.servicesDuration,
            helper: l10n.servicesDurationHint,
            error: problems.contains(ServiceProblem.duration)
                ? l10n.servicesDurationRange('${ServiceLimits.minMinutes}', '${ServiceLimits.maxMinutes}')
                : problems.contains(ServiceProblem.offeredWithoutDuration)
                ? l10n.servicesOfferedNeedsDuration
                : null,
            keyboardType: TextInputType.number,
          ),
        ),
        const FormGap(),
      ],
    );
  }
}
