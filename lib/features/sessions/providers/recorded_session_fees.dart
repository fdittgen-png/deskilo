// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of freelance teachers as the pages show them while the app is being filmed: a teacher under the name of the
// practitioners' own page, a supplier under the one of the suppliers' page. Amounts, days and bills stay, and every command
// names its statement, its supplier and its lines by id, so it works on the true ones.
import '../../../core/privacy/recording_privacy.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_statements.dart';
import 'recorded_sessions.dart';

/// The [line] with its teacher invented; what it was written for is free text and becomes a reference.
SessionFeeLine _line(SessionFeeLine line, PractitionerKeys keys) => SessionFeeLine(
  id: line.id,
  kind: line.kind,
  feeMinor: line.feeMinor,
  sessionId: line.sessionId,
  practitionerId: line.practitionerId,
  practitionerName: switch (line.practitionerName) {
    final name? => recordingPractitionerName(keys, name, id: line.practitionerId),
    null => null,
  },
  serviceId: line.serviceId,
  serviceName: line.serviceName,
  day: line.day,
  startsAt: line.startsAt,
  minutes: line.minutes,
  calledOff: line.calledOff,
  booked: line.booked,
  attended: line.attended,
  noShows: line.noShows,
  lateCancelled: line.lateCancelled,
  basis: line.basis,
  rateMinor: line.rateMinor,
  label: switch (line.label) { final text? => recordingReference(text), null => null },
  correctsLineId: line.correctsLineId,
);

/// The session [s] still to settle, its teacher invented.
FeeSessionToSettle _toSettle(FeeSessionToSettle s, PractitionerKeys keys) => FeeSessionToSettle(
  sessionId: s.sessionId,
  revision: s.revision,
  practitionerId: s.practitionerId,
  practitionerName: recordingPractitionerName(keys, s.practitionerName, id: s.practitionerId),
  serviceId: s.serviceId,
  serviceName: s.serviceName,
  engagementId: s.engagementId,
  day: s.day,
  startsAt: s.startsAt,
  minutes: s.minutes,
  reason: s.reason,
  choices: s.choices,
);

/// The statement [s] with the names given here in the place of its own.
SessionFeeStatement _statement(
  SessionFeeStatement s, {
  String? supplierName,
  List<SessionFeeLine>? lines,
  List<FeeSessionToSettle>? toSettle,
}) => SessionFeeStatement(
  id: s.id,
  supplierId: s.supplierId,
  supplierName: supplierName ?? s.supplierName,
  periodStart: s.periodStart,
  periodEnd: s.periodEnd,
  currency: s.currency,
  confirmed: s.confirmed,
  revision: s.revision,
  lines: lines ?? s.lines,
  totalMinor: s.totalMinor,
  confirmedAt: s.confirmedAt,
  toSettle: toSettle ?? s.toSettle,
  document: s.document,
  generated: s.generated,
  invoice: s.invoice,
  differenceMinor: s.differenceMinor,
  acceptedDifferenceMinor: s.acceptedDifferenceMinor,
  makesBill: s.makesBill,
);

/// What the desk reads of the fees, every supplier invented under the key it has in [keys], supplier id → key.
FeeStatementsRead recordingFeeSuppliers(FeeStatementsRead read, Map<String, String> keys) {
  String name(String id, String real) => recordingName(keys[id] ?? id, real);
  return FeeStatementsRead(
    statements: [for (final s in read.statements) _statement(s, supplierName: name(s.supplierId, s.supplierName))],
    suppliers: [
      for (final s in read.suppliers)
        FeeSupplier(id: s.id, name: name(s.id, s.name), active: s.active, teachers: s.teachers),
    ],
  );
}

/// What the desk reads of the fees, every teacher invented and what a line was written for a reference.
FeeStatementsRead recordingFeeTeachers(FeeStatementsRead read, PractitionerKeys keys) => FeeStatementsRead(
  statements: [
    for (final s in read.statements)
      _statement(
        s,
        lines: [for (final l in s.lines) _line(l, keys)],
        toSettle: [for (final t in s.toSettle) _toSettle(t, keys)],
      ),
  ],
  suppliers: [
    for (final s in read.suppliers)
      FeeSupplier(
        id: s.id,
        name: s.name,
        active: s.active,
        teachers: [for (final t in s.teachers) recordingPractitionerName(keys, t)],
      ),
  ],
);

/// A teacher's own statement [s], the name on its lines invented.
MyFeeStatement recordingMyFees(MyFeeStatement s, PractitionerKeys keys) => MyFeeStatement(
  id: s.id,
  periodStart: s.periodStart,
  periodEnd: s.periodEnd,
  currency: s.currency,
  confirmedAt: s.confirmedAt,
  totalMinor: s.totalMinor,
  lines: [for (final l in s.lines) _line(l, keys)],
);
