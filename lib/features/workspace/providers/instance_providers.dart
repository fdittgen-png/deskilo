// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/context_client_providers.dart';
import '../../../core/session/session_source.dart';
import '../../../core/time/clock.dart';
import '../application/instance_roles.dart';
import '../data/supabase_installation_features_repository.dart';
import '../data/supabase_instance_repository.dart';
import '../domain/installation_features.dart';
import '../domain/instance_responsibles.dart';
import '../domain/instance_trace_report.dart';
import '../domain/instance_trace_timings.dart';
import '../domain/workspace_feature.dart';

part 'instance_providers.g.dart';

/// #1829 — the instance owner and delegates (0314).
@Riverpod(keepAlive: true)
InstanceRepository instanceRepository(Ref ref) =>
    SupabaseInstanceRepository(ref.watch(personalClientProvider));

/// Who answers for this installation, as the server says now. Refreshed by
/// invalidation after a delegation, a withdrawal or a claim.
@riverpod
Future<InstanceResponsibles> instanceResponsibles(Ref ref) =>
    ref.watch(instanceRepositoryProvider).responsibles();

/// #4416 — one page of the error reports, older than [before] (null: the
/// newest), for the installation's operator.
final instanceTraceReportsProvider = FutureProvider.autoDispose
    .family<List<InstanceTraceReport>, DateTime?>(
      (ref, before) =>
          ref.watch(instanceRepositoryProvider).traceReports(before: before),
      name: 'instanceTraceReportsProvider',
    );

/// The error reports of one number for support, for the installation's operator.
final instanceTraceReportsOfNumberProvider = FutureProvider.autoDispose.family<List<InstanceTraceReport>, String>(
  (ref, number) => ref.watch(instanceRepositoryProvider).traceReports(number: number),
  name: 'instanceTraceReportsOfNumberProvider',
);

/// #4731 — the forms' timings of the last [hours] hours, for the installation's operator.
final instanceTimingOverviewProvider = FutureProvider.autoDispose.family<TimingOverview, int>(
  (ref, hours) => ref
      .watch(instanceRepositoryProvider)
      .timingOverview(since: ref.read(realClockProvider).now().subtract(Duration(hours: hours))),
  name: 'instanceTimingOverviewProvider',
);

/// #4731 — where the time of one form went in the last hours, by its route.
final instanceFormBreakdownProvider = FutureProvider.autoDispose.family<FormBreakdown, ({String route, int hours})>(
  (ref, q) => ref
      .watch(instanceRepositoryProvider)
      .formBreakdown(q.route, since: ref.read(realClockProvider).now().subtract(Duration(hours: q.hours))),
  name: 'instanceFormBreakdownProvider',
);

/// How full the server is, for its operator; null from a server that does not know it yet.
final instanceCapacityProvider = FutureProvider.autoDispose<InstanceCapacity?>(
  (ref) => ref.watch(instanceRepositoryProvider).capacity(),
  name: 'instanceCapacityProvider',
);

/// The operator says how many businesses the server takes and whether it takes new ones; the figures are read again.
final changeInstanceCapacityProvider = Provider<Future<void> Function({required int limit, required bool takesNew})>(
  (ref) => ({required limit, required takesNew}) async {
    await ref.read(instanceRepositoryProvider).setCapacity(limit: limit, takesNew: takesNew);
    ref.invalidate(instanceCapacityProvider);
  },
);

/// What the jobs of the installation did, for its operator; null from a server that does not say it yet.
final instanceJobsProvider = FutureProvider.autoDispose<InstallationJobs?>(
  (ref) => ref.watch(instanceRepositoryProvider).jobs(),
  retry: (_, _) => null,
  name: 'instanceJobsProvider',
);

/// The businesses whose chosen date is stuck on a day, for the operator of the installation; null from an older server.
final stuckBusinessesProvider = FutureProvider.autoDispose<List<StuckBusiness>?>(
  (ref) => ref.watch(instanceRepositoryProvider).stuckBusinesses(),
  retry: (_, _) => null,
  name: 'stuckBusinessesProvider',
);

/// The other servers this one names, for its operator; null from a server that has no such list yet.
final linkedServersProvider = FutureProvider.autoDispose<LinkedServers?>(
  (ref) => ref.watch(instanceRepositoryProvider).linkedServers(),
  retry: (_, _) => null,
  name: 'linkedServersProvider',
);

/// The operator stores the whole list of other servers; it is read again.
final changeLinkedServersProvider = Provider<Future<void> Function(List<String> servers)>(
  (ref) => (servers) async {
    await ref.read(instanceRepositoryProvider).setLinkedServers(servers);
    ref.invalidate(linkedServersProvider);
  },
);

/// What the owner asks of the instance's roles (#1829).
@Riverpod(keepAlive: true)
InstanceRoles instanceRoles(Ref ref) =>
    InstanceRoles(ref.watch(instanceRepositoryProvider));

// #4735 -- the installation's own flags, read from the personal home (installation_features_v1): each flag of the
// person's own layer is on as the installation says, or as the registry's default while it has not said it.

/// Where the installation's flags are read and switched (the Demo states them instead).
@visibleForTesting
final installationFeaturesRepositoryProvider =
    Provider<InstallationFeaturesRepository>(
      (ref) => SupabaseInstallationFeaturesRepository(
        ref.watch(personalClientProvider),
      ),
    );

/// The installation's flags as it serves them to a signed-in person, read again at each sign-in; signed out, or after a
/// failed read, the built-in defaults hold.
final installationFeaturesProvider = FutureProvider<Map<String, bool>>(
  (ref) async {
    if (await ref.watch(sessionStateProvider.future) == null) return const {};
    return ref.watch(installationFeaturesRepositoryProvider).read();
  },
  retry: (_, _) => null,
  name: 'installationFeaturesProvider',
);

/// Whether [feature], one of [installationFeatures], is on for this installation.
final installationFeatureOnProvider = Provider.family<bool, WorkspaceFeature>(
  (ref, feature) => installationFeatureOn(
    ref.watch(installationFeaturesProvider).value,
    feature,
  ),
);

/// The platform owner switches one of the installation's flags; the flags are read again.
final switchInstallationFeatureProvider =
    Provider<Future<void> Function(WorkspaceFeature, {required bool on})>(
      (ref) => (feature, {required on}) async {
        await ref
            .read(installationFeaturesRepositoryProvider)
            .set(feature, on: on);
        ref.invalidate(installationFeaturesProvider);
      },
    );
