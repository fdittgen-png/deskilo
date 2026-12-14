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
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../workspace/domain/known_business_kind.dart';
import '../../domain/service_session_facts.dart';

/// #3641 -- the way of offering a session the business kind [kindCode] proposes first: a studio gives classes, a practice
/// and a salon appointments; any other kind, or none, keeps the product's order.
ServiceOffer? firstOfferOf(String? kindCode) => switch (KnownBusinessKind.fromCode(kindCode)) {
  KnownBusinessKind.studio => ServiceOffer.klass,
  KnownBusinessKind.practice || KnownBusinessKind.salon => ServiceOffer.appointment,
  _ => null,
};

/// The known ways of offering a session, [first] ahead of the others, which keep the product's order.
List<ServiceOffer> offerChoices(ServiceOffer? first) => [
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
      capacity = TextEditingController(text: held.usualCapacity?.toString() ?? ''),
      level = TextEditingController(text: held.level),
      roomKind = TextEditingController(text: held.roomKind);

  final ServiceSessionFacts _held;
  final TextEditingController capacity;
  final TextEditingController level;
  final TextEditingController roomKind;
  ServiceOffer? _offer;
  bool _online;

  /// null: not a session.
  ServiceOffer? get offer => _offer;
  set offer(ServiceOffer? value) {
    _offer = value;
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
  );

  @override
  void dispose() {
    capacity.dispose();
    level.dispose();
    roomKind.dispose();
    super.dispose();
  }
}

/// The session fields of the service sheet.
class ServiceSessionFields extends StatelessWidget {
  const ServiceSessionFields({super.key, required this.draft, this.capacityProblem = false, this.first});

  final ServiceSessionDraft draft;
  final bool capacityProblem;

  /// The way of offering the business kind proposes first ([firstOfferOf]).
  final ServiceOffer? first;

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
                      for (final o in offerChoices(first))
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
              AppTextField(
                key: const ValueKey('services-level'),
                controller: draft.level,
                label: l10n.servicesLevel,
                maxLength: ServiceSessionFacts.labelMaxLength,
              ),
              AppTextField(
                key: const ValueKey('services-room-kind'),
                controller: draft.roomKind,
                label: l10n.servicesRoomKind,
                maxLength: ServiceSessionFacts.labelMaxLength,
              ),
              AppSwitchRow(
                key: const ValueKey('services-online'),
                title: l10n.servicesOnline,
                value: draft.online,
                onChanged: (v) => draft.online = v,
              ),
            ],
          ],
        );
      },
    );
  }
}
