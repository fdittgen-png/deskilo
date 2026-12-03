// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- how a service is offered as a session, in the service sheet while the sessions are on: as a class, an
// appointment or a course, its usual capacity, its level, the kind of room it needs and whether it is given online. A way of
// offering this app does not know is shown as such and kept: it is never changed by saving.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/service_session_facts.dart';

/// The session fields of the service sheet; the sheet keeps their state.
class ServiceSessionFields extends StatelessWidget {
  const ServiceSessionFields({
    super.key,
    required this.offer,
    required this.onOffer,
    required this.capacity,
    required this.level,
    required this.roomKind,
    required this.online,
    required this.onOnline,
    this.capacityProblem = false,
  });

  /// null: not a session.
  final ServiceOffer? offer;
  final ValueChanged<ServiceOffer?> onOffer;
  final TextEditingController capacity;
  final TextEditingController level;
  final TextEditingController roomKind;
  final bool online;
  final ValueChanged<bool> onOnline;
  final bool capacityProblem;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final offered = offer != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        DropdownButtonFormField<ServiceOffer?>(
          key: const ValueKey('services-offered-as'),
          initialValue: offer,
          decoration: InputDecoration(labelText: l10n.servicesOfferedAs),
          items: [
            DropdownMenuItem(child: Text(l10n.servicesOfferedNone)),
            DropdownMenuItem(value: ServiceOffer.klass, child: Text(l10n.servicesOfferedClass)),
            DropdownMenuItem(value: ServiceOffer.appointment, child: Text(l10n.servicesOfferedAppointment)),
            DropdownMenuItem(value: ServiceOffer.course, child: Text(l10n.servicesOfferedCourse)),
            if (offer == ServiceOffer.unknown)
              DropdownMenuItem(value: ServiceOffer.unknown, child: Text(l10n.servicesOfferedUnknown)),
          ],
          // a way of offering this app does not know is kept as it is
          onChanged: offer == ServiceOffer.unknown ? null : onOffer,
        ),
        if (offered) ...[
          AppTextField(
            key: const ValueKey('services-usual-capacity'),
            controller: capacity,
            label: l10n.servicesUsualCapacity,
            keyboardType: TextInputType.number,
            error: capacityProblem ? l10n.servicesUsualCapacityRange('${ServiceSessionFacts.maxUsualCapacity}') : null,
          ),
          AppTextField(
            key: const ValueKey('services-level'),
            controller: level,
            label: l10n.servicesLevel,
            maxLength: ServiceSessionFacts.labelMaxLength,
          ),
          AppTextField(
            key: const ValueKey('services-room-kind'),
            controller: roomKind,
            label: l10n.servicesRoomKind,
            maxLength: ServiceSessionFacts.labelMaxLength,
          ),
          SwitchListTile(
            key: const ValueKey('services-online'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.servicesOnline),
            value: online,
            onChanged: onOnline,
          ),
        ],
      ],
    );
  }
}
