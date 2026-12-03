// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the words of the session model's refusals (1065): DKO01 a rule of a room, a practitioner or a session,
// the detail naming which; DKO02 a practitioner or a room already occupied for that time.
import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';

void registerSessionRefusals() => FeatureRefusals.register(_sessionWords);

String? _sessionWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dko01 => _ruleWords(l10n, details),
  DkCode.dko02 => details == _roomTaken ? l10n.refusalSessionRoomTaken : l10n.refusalSessionPractitionerTaken,
  _ => null,
};

String _ruleWords(AppLocalizations l10n, String? details) => switch (details) {
  _roomRequired => l10n.refusalSessionRoomRequired,
  _appointmentCapacity => l10n.refusalSessionAppointmentCapacity,
  _practitionerService => l10n.refusalSessionPractitionerService,
  _serviceNotOffered => l10n.refusalSessionServiceNotOffered,
  _memberLinkElsewhere => l10n.refusalSessionMemberLink,
  _consentSelfOnly => l10n.refusalSessionConsent,
  _ => l10n.refusalSessionRule,
};

// the details 1065 raises, as the server writes them
const _roomTaken = 'room_taken';
const _roomRequired = 'room_required';
const _appointmentCapacity = 'appointment_capacity';
const _practitionerService = 'practitioner_service';
const _serviceNotOffered = 'service_not_offered';
const _memberLinkElsewhere = 'member_link_elsewhere';
const _consentSelfOnly = 'consent_self_only';
