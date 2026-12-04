// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the words of the session model's refusals (1065): DKO01 a rule of a room, a practitioner or a session,
// the detail naming which; DKO02 a practitioner or a room already occupied for that time. #3633 (1073): DKO03 nothing a
// person holds pays for a session; DKO04 a freeze of what they hold refused, the detail's reason naming why. (1075):
// DKO05 a sale or a grant of a session product refused.
import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';

void registerSessionRefusals() => FeatureRefusals.register(_sessionWords);

String? _sessionWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dko01 => _ruleWords(l10n, details),
  DkCode.dko02 => details == _roomTaken ? l10n.refusalSessionRoomTaken : l10n.refusalSessionPractitionerTaken,
  DkCode.dko03 => l10n.refusalSessionNothingToTake,
  DkCode.dko05 => switch (_reasonOf(details)) {
    _saleCurrency => l10n.refusalSessionSaleCurrency,
    _creditReason || _grantReason => l10n.refusalSessionSaleReason,
    _ => l10n.refusalSessionSaleRefused,
  },
  DkCode.dko04 => switch (_reasonOf(details)) {
    _freezeOverlap => l10n.refusalSessionFreezeOverlap,
    _freezeInThePast => l10n.refusalSessionFreezePast,
    _ => l10n.refusalSessionFreezeRefused,
  },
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

/// The reason a refusal's detail names (`{"reason": "..."}`, 1073), or null.
String? _reasonOf(String? details) => RegExp(r'"reason":\s*"(\w+)"').firstMatch(details ?? '')?.group(1);

// the details 1065 raises, as the server writes them
const _roomTaken = 'room_taken';
const _roomRequired = 'room_required';
const _appointmentCapacity = 'appointment_capacity';
const _practitionerService = 'practitioner_service';
const _serviceNotOffered = 'service_not_offered';
const _memberLinkElsewhere = 'member_link_elsewhere';
const _consentSelfOnly = 'consent_self_only';
// the reasons of a refused freeze 1073 raises
const _freezeOverlap = 'overlap';
const _freezeInThePast = 'in_the_past';
// the reasons of a refused sale or grant 1075 raises
const _saleCurrency = 'currency';
const _creditReason = 'credit_reason';
const _grantReason = 'grant_reason';
