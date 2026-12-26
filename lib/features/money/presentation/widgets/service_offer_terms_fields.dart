// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 2 -- what a public price is compared by, in the service sheet while the service is public: the unit it
// is per, what it offers, for how many, who may take it, and the fees on top. Each is optional: a term left empty keeps
// the service from being compared with others on the public page, it never guesses one.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/service_offer_terms.dart';
import '../../providers/credit_providers.dart' show spaceCurrencyProvider;

/// What the terms fields hold while the sheet is open; the sheet reads [terms] when it saves.
class ServiceOfferTermsDraft extends ChangeNotifier {
  ServiceOfferTermsDraft(ServiceOfferTerms held, {required String feesText})
    : party = TextEditingController(text: held.partySize?.toString() ?? ''),
      fees = TextEditingController(text: feesText),
      _unit = held.unit,
      _resource = held.resource,
      _eligibility = held.eligibility;

  final TextEditingController party;
  final TextEditingController fees;
  ServiceOfferUnit? _unit;
  String? _resource;
  String? _eligibility;

  ServiceOfferUnit? get unit => _unit;
  set unit(ServiceOfferUnit? value) {
    _unit = value;
    notifyListeners();
  }

  String? get resource => _resource;
  set resource(String? value) {
    _resource = value;
    notifyListeners();
  }

  String? get eligibility => _eligibility;
  set eligibility(String? value) {
    _eligibility = value;
    notifyListeners();
  }

  /// Whether the party size typed is no number of people the server accepts (empty is no answer, not a problem).
  bool get partyProblem {
    final text = party.text.trim();
    final n = int.tryParse(text);
    return text.isNotEmpty &&
        (n == null || n < 1 || n > ServiceOfferLimits.maxPartySize);
  }

  /// The terms the fields say, read with [format]; null when a number was typed that is not one.
  ServiceOfferTerms? terms(AppFormat format) {
    if (partyProblem) return null;
    final feesText = fees.text.trim();
    final feesCents = feesText.isEmpty ? null : format.parseMinor(feesText);
    if (feesText.isNotEmpty && (feesCents == null || feesCents < 0)) {
      return null;
    }
    return ServiceOfferTerms(
      unit: _unit,
      resource: _resource,
      partySize: int.tryParse(party.text.trim()),
      eligibility: _eligibility,
      feesCents: feesCents,
    );
  }

  @override
  void dispose() {
    party.dispose();
    fees.dispose();
    super.dispose();
  }
}

/// The terms fields of the service sheet.
class ServiceOfferTermsFields extends ConsumerWidget {
  const ServiceOfferTermsFields({
    super.key,
    required this.draft,
    this.feesProblem = false,
  });

  final ServiceOfferTermsDraft draft;
  final bool feesProblem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) => FormSection(
        title: l10n.serviceOfferTermsSection,
        children: [
          Text(l10n.serviceOfferTermsHint),
          const FormGap(),
          AppDropdownField<ServiceOfferUnit?>(
            key: const ValueKey('services-offer-unit'),
            label: l10n.serviceOfferUnit,
            value: draft.unit,
            items: [
              (null, l10n.serviceOfferNotStated),
              for (final u in ServiceOfferUnit.values) (u, serviceOfferUnitLabel(l10n, u)),
            ],
            onChanged: (u) => draft.unit = u,
          ),
          const FormGap(),
          AppDropdownField<String?>(
            key: const ValueKey('services-offer-resource'),
            label: l10n.serviceOfferResource,
            value: draft.resource,
            items: [
              (null, l10n.serviceOfferNotStated),
              for (final r in {...serviceOfferResources, ?draft.resource})
                (r, serviceOfferResourceLabel(l10n, r)),
            ],
            onChanged: (r) => draft.resource = r,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('services-offer-party'),
            controller: draft.party,
            label: l10n.serviceOfferPartySize,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            error: draft.partyProblem
                ? l10n.serviceOfferPartySizeProblem(
                    ServiceOfferLimits.maxPartySize,
                  )
                : null,
          ),
          const FormGap(),
          AppDropdownField<String?>(
            key: const ValueKey('services-offer-eligibility'),
            label: l10n.serviceOfferEligibility,
            value: draft.eligibility,
            items: [
              (null, l10n.serviceOfferNotStated),
              for (final e in {
                ...serviceOfferEligibilities,
                ?draft.eligibility,
              })
                (e, serviceOfferEligibilityLabel(l10n, e)),
            ],
            onChanged: (e) => draft.eligibility = e,
          ),
          const FormGap(),
          AppAmountField(
            key: const ValueKey('services-offer-fees'),
            controller: draft.fees,
            label: l10n.serviceOfferFees,
            currency: ref.watch(spaceCurrencyProvider) ?? '',
            allowNegative: false,
            error: feesProblem ? l10n.serviceOfferFeesProblem : null,
            helper: l10n.serviceOfferFeesHint,
          ),
        ],
      ),
    );
  }
}

/// What the form calls the unit [u].
String serviceOfferUnitLabel(AppLocalizations l10n, ServiceOfferUnit u) => switch (u) {
  ServiceOfferUnit.session => l10n.serviceOfferUnitSession,
  ServiceOfferUnit.day => l10n.serviceOfferUnitDay,
  ServiceOfferUnit.month => l10n.serviceOfferUnitMonth,
};

/// The words of the resource types this app offers; one a newer app or a file stored is shown as it is.
String serviceOfferResourceLabel(AppLocalizations l10n, String r) =>
    _resourceWords[r]?.call(l10n) ?? r;

final Map<String, String Function(AppLocalizations)> _resourceWords = {
  'desk': (l) => l.serviceOfferResourceDesk,
  'office': (l) => l.serviceOfferResourceOffice,
  'meeting_room': (l) => l.serviceOfferResourceMeetingRoom,
  'parking': (l) => l.serviceOfferResourceParking,
  'event_space': (l) => l.serviceOfferResourceEventSpace,
  'class': (l) => l.serviceOfferResourceClass,
  'appointment': (l) => l.serviceOfferResourceAppointment,
};

/// What the form calls those who may take the offer; a value it does not know is said as it is stored.
String serviceOfferEligibilityLabel(AppLocalizations l10n, String e) =>
    _eligibilityWords[e]?.call(l10n) ?? e;

final Map<String, String Function(AppLocalizations)> _eligibilityWords = {
  'anyone': (l) => l.serviceOfferEligibilityAnyone,
  'members': (l) => l.serviceOfferEligibilityMembers,
};
