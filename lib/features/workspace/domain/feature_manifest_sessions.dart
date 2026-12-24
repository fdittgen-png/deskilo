// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

/// The flags of the classes and courses added since the studio's first release, after the business's records, in
/// display order.
const Map<WorkspaceFeature, FeatureManifestEntry> sessionsFeatureManifest = {
  // A class or a course one joins on request: the person sends a request, the business accepts or declines it, and an
  // accepted request books through the ordinary booking. A request holds no place while it waits. Proposed by the studio
  // kind; off by default elsewhere.
  WorkspaceFeature.sessionRequests: FeatureManifestEntry(
    feature: WorkspaceFeature.sessionRequests,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.sessions,
    defaultOn: false,
    since: 1257,
  ),
  // A practitioner reserves a room for a time, for the business's sessions or their own work; the reservation takes the
  // room like a class does. Proposed by the studio kind; off by default elsewhere.
  WorkspaceFeature.sessionRoomReservations: FeatureManifestEntry(
    feature: WorkspaceFeature.sessionRoomReservations,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.sessions,
    defaultOn: false,
    since: 1267,
  ),
  // A room reserved for a practitioner's own work costs them its price, invoiced per reservation or per month. The server
  // also asks for standaloneInvoicing, whose invoices it makes; without it nothing is charged.
  WorkspaceFeature.sessionRoomHire: FeatureManifestEntry(
    feature: WorkspaceFeature.sessionRoomHire,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.sessionRoomReservations,
    defaultOn: false,
    since: 1286,
  ),
  // Set what a freelance teacher earns per session or per hour. Each month you confirm one statement per teacher, and
  // the business owes exactly that once, whether the teacher’s own invoice comes before or after. Needs the supplier
  // bills: the server also asks for purchases.
  WorkspaceFeature.sessionFreelanceFees: FeatureManifestEntry(
    feature: WorkspaceFeature.sessionFreelanceFees,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.sessions,
    defaultOn: false,
    since: 1327,
  ),
  // A person asks for time off or reports an urgent absence. The people named in the validation rule decide. Classes
  // and appointments show who is away, and nobody else learns why. Asked for.
  WorkspaceFeature.memberAbsences: FeatureManifestEntry(
    feature: WorkspaceFeature.memberAbsences,
    surface: FeatureSurface.calendar,
    tier: FeatureTier.platform,
    defaultOn: false,
    since: 1341,
  ),
};
