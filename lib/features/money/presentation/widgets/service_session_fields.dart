// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- how a service is offered as a session, in the service sheet while the sessions are on: as a class, an
// appointment or a course, its usual capacity, its level, the kind of room it needs and whether it is given online. A way of
// offering or a delivery this app does not know is shown as such and kept: it is never changed by saving. #3641 -- the
// business kind's way comes first: a studio lists a class first, a practice and a salon an appointment.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/rate_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/service_session_facts.dart';
import 'service_level_field.dart';
import 'service_room_kind_field.dart';

/// The known ways of offering a session, [first] ahead of the others, which keep the product's order.
List<ServiceOffer> _offerChoices(ServiceOffer? first) => [
  if (first != null && first != ServiceOffer.unknown) first,
  for (final o in const [ServiceOffer.klass, ServiceOffer.appointment, ServiceOffer.course])
    if (o != first) o,
];

/// What the session fields hold while the sheet is open; the sheet reads [facts] when it saves.
class ServiceSessionDraft extends ChangeNotifier {
  ServiceSessionDraft(ServiceSessionFacts held)
    : _held = held,
      _offer = held.offeredAs,
      _online = held.delivery == ServiceDelivery.online,
      _join = held.join,
      capacity = TextEditingController(text: held.usualCapacity?.toString() ?? ''),
      level = TextEditingController(text: held.level),
      roomKind = TextEditingController(text: held.roomKind),
      bufferBefore = TextEditingController(text: held.appointment.bufferBefore?.toString() ?? ''),
      bufferAfter = TextEditingController(text: held.appointment.bufferAfter?.toString() ?? ''),
      step = TextEditingController(text: held.appointment.step?.toString() ?? ''),
      deposit = TextEditingController(text: held.appointment.depositPercent?.toString() ?? '');

  final ServiceSessionFacts _held;
  final TextEditingController capacity;
  final TextEditingController level;
  final TextEditingController roomKind;

  /// #3637 -- an appointment's own buffers and step; empty follows the business.
  final TextEditingController bufferBefore;
  final TextEditingController bufferAfter;
  final TextEditingController step;

  /// The share of the price asked as a deposit; empty follows the business.
  final TextEditingController deposit;
  ServiceOffer? _offer;
  bool _online;
  ServiceJoin? _join;

  /// How a class or a course of the service is joined; null follows the business.
  ServiceJoin? get join => _join;
  set join(ServiceJoin? value) {
    _join = value;
    notifyListeners();
  }

  /// null: not a session.
  ServiceOffer? get offer => _offer;
  set offer(ServiceOffer? value) {
    _offer = value;
    _offerChosen = true;
    notifyListeners();
  }

  /// Whether the person chose the way of offering: from then on nothing is proposed over it.
  bool _offerChosen = false;

  /// Presets a new service with the way of offering its kind of business proposes, until the person chose one.
  void propose(ServiceOffer? first) {
    if (_offerChosen || first == null || first == ServiceOffer.unknown || first == _offer) return;
    _offer = first;
    notifyListeners();
  }

  bool get online => _online;
  set online(bool value) {
    _online = value;
    notifyListeners();
  }

  /// What the fields say of the session columns.
  ServiceSessionFacts get facts => ServiceSessionFacts(
    offeredAs: _offer,
    usualCapacity: int.tryParse(capacity.text.trim()),
    level: level.text,
    roomKind: roomKind.text,
    // a delivery this app does not know is kept while the switch was left off
    delivery: _online
        ? ServiceDelivery.online
        : _held.delivery == ServiceDelivery.unknown
        ? ServiceDelivery.unknown
        : ServiceDelivery.onSite,
    ruleOverrides: _held.ruleOverrides,
    join: _join,
    appointment: AppointmentTimes(
      bufferBefore: int.tryParse(bufferBefore.text.trim()),
      bufferAfter: int.tryParse(bufferAfter.text.trim()),
      step: int.tryParse(step.text.trim()),
      depositPercent: int.tryParse(deposit.text.trim()),
    ),
  );

  @override
  void dispose() {
    capacity.dispose();
    level.dispose();
    roomKind.dispose();
    bufferBefore.dispose();
    bufferAfter.dispose();
    step.dispose();
    deposit.dispose();
    super.dispose();
  }
}

/// The session fields of the service sheet.
class ServiceSessionFields extends StatelessWidget {
  const ServiceSessionFields({
    super.key,
    required this.draft,
    required this.workspaceId,
    this.capacityProblem = false,
    this.first,
    this.appointmentTimes = false,
    this.timesProblem = false,
    this.depositUnavailableIn,
    this.depositArrhes = false,
    this.joinModes = false,
  });

  final ServiceSessionDraft draft;
  final String workspaceId;

  /// The classes on request are on: a class or a course sets how it is joined.
  final bool joinModes;
  final bool capacityProblem;

  /// The way of offering the business kind proposes first (`kindFirstSessionOfferProvider`).
  final ServiceOffer? first;

  /// #3637 -- the appointments are on: an appointment's buffers and step are its own to set.
  final bool appointmentTimes;
  final bool timesProblem;

  /// The name of the business's country when no deposit is invoiced there: the deposit field says so and takes none.
  final String? depositUnavailableIn;

  /// Whether the business's invoices call the deposit arrhes.
  final bool depositArrhes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final offer = draft.offer;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormGap(),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<ServiceOffer?>(
                    key: const ValueKey('services-offered-as'),
                    initialValue: offer,
                    decoration: InputDecoration(labelText: l10n.servicesOfferedAs),
                    items: [
                      DropdownMenuItem(child: Text(l10n.servicesOfferedNone)),
                      for (final o in _offerChoices(first))
                        DropdownMenuItem(
                          value: o,
                          child: Text(switch (o) {
                            ServiceOffer.klass => l10n.servicesOfferedClass,
                            ServiceOffer.appointment => l10n.servicesOfferedAppointment,
                            ServiceOffer.course => l10n.servicesOfferedCourse,
                            ServiceOffer.unknown => l10n.servicesOfferedUnknown,
                          }),
                        ),
                      if (offer == ServiceOffer.unknown)
                        DropdownMenuItem(value: ServiceOffer.unknown, child: Text(l10n.servicesOfferedUnknown)),
                    ],
                    // a way of offering this app does not know is kept as it is
                    onChanged: offer == ServiceOffer.unknown ? null : (o) => draft.offer = o,
                  ),
                ),
                HelpDot(l10n.servicesOfferedAs, anchor: HelpAnchor.serviceSession),
              ],
            ),
            if (offer != null) ...[
              const FormGap(),
              AppTextField(
                key: const ValueKey('services-usual-capacity'),
                controller: draft.capacity,
                label: l10n.servicesUsualCapacity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                error: capacityProblem
                    ? l10n.servicesUsualCapacityRange('${ServiceSessionFacts.maxUsualCapacity}')
                    : null,
              ),
              const FormGap(),
              ServiceLevelField(level: draft.level),
              const FormGap(),
              ServiceRoomKindField(workspaceId: workspaceId, kind: draft.roomKind, facts: () => draft.facts),
              const FormGap(),
              AppSwitchRow(
                key: const ValueKey('services-online'),
                title: l10n.servicesOnline,
                value: draft.online,
                onChanged: (v) => draft.online = v,
              ),
              if (joinModes && (offer == ServiceOffer.klass || offer == ServiceOffer.course)) ...[
                const FormGap(),
                _JoinModeField(draft),
              ],
              if (appointmentTimes && offer == ServiceOffer.appointment) _AppointmentTimesFields(draft, problem: timesProblem, depositArrhes: depositArrhes, depositUnavailableIn: depositUnavailableIn),
            ],
          ],
        );
      },
    );
  }
}

/// How a class or a course of the service is joined: as the business sets it, by booking a place, or on request. A way
/// this app does not know is shown as such and kept.
class _JoinModeField extends StatelessWidget {
  const _JoinModeField(this.draft);

  final ServiceSessionDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final join = draft.join;
    return AppDropdownField<ServiceJoin?>(
      key: const ValueKey('services-join-mode'),
      value: join,
      label: l10n.servicesJoinMode,
      help: HelpDot(l10n.servicesJoinMode, anchor: HelpAnchor.serviceSession),
      items: [
        (null, l10n.servicesJoinModeBusiness),
        (ServiceJoin.direct, l10n.settingChoiceSessionsJoinModeDirect),
        (ServiceJoin.request, l10n.settingChoiceSessionsJoinModeRequest),
        if (join == ServiceJoin.unknown) (ServiceJoin.unknown, l10n.servicesOfferedUnknown),
      ],
      // a way this app does not know is kept as the server has it
      onChanged: join == ServiceJoin.unknown ? null : (j) => draft.join = j,
    );
  }
}

/// #3637 -- an appointment's buffers before and after and the step of its free times; an empty field follows the
/// business's setting.
class _AppointmentTimesFields extends StatelessWidget {
  const _AppointmentTimesFields(this.draft, {required this.problem, required this.depositArrhes, this.depositUnavailableIn});

  final ServiceSessionDraft draft;
  final bool problem;
  final String? depositUnavailableIn;
  final bool depositArrhes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.servicesAppointmentTimes, style: Theme.of(context).textTheme.titleSmall)),
            HelpDot(l10n.servicesAppointmentTimes, anchor: HelpAnchor.sessionAppointments),
          ],
        ),
        AppTextField(
          key: const ValueKey('services-buffer-before'),
          controller: draft.bufferBefore,
          label: l10n.servicesBufferBefore,
          keyboardType: TextInputType.number,
          inputFormatters: digits,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('services-buffer-after'),
          controller: draft.bufferAfter,
          label: l10n.servicesBufferAfter,
          keyboardType: TextInputType.number,
          inputFormatters: digits,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('services-appointment-step'),
          controller: draft.step,
          label: l10n.servicesAppointmentStep,
          keyboardType: TextInputType.number,
          inputFormatters: digits,
          error: problem
              ? l10n.servicesAppointmentTimesRange(
                  '${AppointmentTimes.maxBuffer}', '${AppointmentTimes.minStep}', '${AppointmentTimes.maxStep}')
              : null,
        ),
        const FormGap(),
        // #3637 -- the deposit's share of the price; where the country invoices none, the field says why and takes none
        ValueListenableBuilder(
          valueListenable: draft.deposit,
          builder: (context, value, _) => AppTextField(
            key: const ValueKey('services-deposit-percent'),
            controller: draft.deposit,
            label: depositArrhes ? l10n.servicesArrhesPercent : l10n.servicesDepositPercent,
            keyboardType: TextInputType.number,
            inputFormatters: digits,
            enabled: depositUnavailableIn == null,
            error: (int.tryParse(value.text.trim()) ?? 0) > AppointmentTimes.maxDepositPercent
                ? l10n.servicesDepositRange(ratePercentText(AppointmentTimes.maxDepositPercent,
                    locale: Localizations.localeOf(context).toLanguageTag()))
                : null,
            helper: switch (depositUnavailableIn) {
              final country? => l10n.servicesDepositUnavailable(country),
              null => l10n.servicesDepositHelp,
            },
          ),
        ),
      ],
    );
  }
}
