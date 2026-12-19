// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- a customer's consent for one purpose and one exact version of its document: given, refused or
// withdrawn, recorded by the customer themselves or by staff who say where it was given. Each decision is a new
// version; none is changed. A consent covers only the document version it names: a new version asks again.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'client_record.dart';

enum ConsentDecision {
  given('given'),
  refused('refused'),
  withdrawn('withdrawn'),
  unknown('');

  const ConsentDecision(this.wire);

  final String wire;

  static ConsentDecision fromWire(String? raw) => switch (raw) {
    'given' => given,
    'refused' => refused,
    'withdrawn' => withdrawn,
    _ => unknown,
  };
}

/// Who recorded a decision: the customer in their own account, or staff on the customer's behalf.
enum ConsentSource {
  subject('subject'),
  staff('staff'),
  unknown('');

  const ConsentSource(this.wire);

  final String wire;

  static ConsentSource fromWire(String? raw) => switch (raw) {
    'subject' => subject,
    'staff' => staff,
    _ => unknown,
  };
}

/// One version of a customer's decision for a purpose.
class ClientConsent {
  const ClientConsent({
    required this.purpose,
    required this.documentVersion,
    required this.version,
    required this.decision,
    required this.source,
    this.evidence,
  });

  factory ClientConsent.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_consents_of_v1');
    return ClientConsent(
      purpose: r.stringOr('purpose'),
      documentVersion: r.stringOr('document_version'),
      version: r.integer('version'),
      decision: ConsentDecision.fromWire(r.stringOrNull('decision')),
      source: ConsentSource.fromWire(r.stringOrNull('source')),
      evidence: r.stringOrNull('evidence'),
    );
  }

  final String purpose;
  final String documentVersion;

  /// The number of this decision among the purpose's: the next one names it as the version it was read at.
  final int version;
  final ConsentDecision decision;
  final ConsentSource source;

  /// Where staff say the customer gave it (a paper form, an e-mail); none for the customer's own decision.
  final String? evidence;
}

/// The latest decision for [purpose] among [consents], or null when none was recorded.
ClientConsent? latestConsent(Iterable<ClientConsent> consents, String purpose) {
  ClientConsent? latest;
  for (final c in consents) {
    if (c.purpose == purpose.trim() && (latest == null || c.version > latest.version)) latest = c;
  }
  return latest;
}

/// Whether [consents] give [purpose] for exactly [documentVersion]: the latest decision is given, for that version.
/// The server's `client_consent_given` answers the same.
bool consentGives(Iterable<ClientConsent> consents, String purpose, String documentVersion) {
  final latest = latestConsent(consents, purpose);
  return latest != null && latest.decision == ConsentDecision.given && latest.documentVersion == documentVersion.trim();
}

/// What a consent form asks before it is sent.
enum ConsentProblem { purpose, documentVersion, evidence, nothingToWithdraw }

/// A decision about to be recorded. [evidence] is asked of staff only.
class ConsentDraft {
  const ConsentDraft({
    required this.purpose,
    required this.documentVersion,
    required this.decision,
    this.evidence,
  });

  final String purpose;
  final String documentVersion;
  final ConsentDecision decision;
  final String? evidence;
}

/// The problems of [draft] recorded by staff ([byStaff]) over the [consents] read; empty when it may be sent.
Set<ConsentProblem> checkConsent(ConsentDraft draft, {required bool byStaff, required List<ClientConsent> consents}) {
  final purpose = draft.purpose.trim();
  final evidence = (draft.evidence ?? '').trim();
  final latest = latestConsent(consents, purpose);
  return {
    if (purpose.isEmpty || purpose.length > ClientRecordLimits.purpose) ConsentProblem.purpose,
    if (draft.documentVersion.trim().isEmpty || draft.documentVersion.trim().length > ClientRecordLimits.documentVersion)
      ConsentProblem.documentVersion,
    if (byStaff && (evidence.isEmpty || evidence.length > ClientRecordLimits.evidence)) ConsentProblem.evidence,
    if (draft.decision == ConsentDecision.withdrawn &&
        (latest?.decision != ConsentDecision.given || latest?.documentVersion != draft.documentVersion.trim()))
      ConsentProblem.nothingToWithdraw,
  };
}
