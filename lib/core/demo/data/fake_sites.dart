// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 -- the in-memory half of Sites: moved verbatim out of the part
// files; the state it reads is `FakeWorkspaceState`.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/site_repository.dart';

import 'demo_feature_gate.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';

mixin FakeSites on FakeWorkspaceState implements SiteRepository {
  /// Gives the floors of a site that is deleted to the default one, or refuses it; the Demo wires it to its plan.
  void Function(String siteId)? leaveSite;

  @override
  Future<List<Site>> fetchSites(String workspaceId) async => sitesOf(workspaceId);

  /// The sites of the space [workspaceId], the default one first.
  List<Site> sitesOf(String workspaceId) => [
    ...sites.where((s) => s.workspaceId == workspaceId && s.isDefault),
    ...sites.where((s) => s.workspaceId == workspaceId && !s.isDefault),
  ];
  @override
  Future<String> upsertSite(
    String workspaceId,
    Site site, {
    bool isNew = false,
  }) async {
    if (isNew) {
      demoRequireFeature(this, WorkspaceFeature.multiSite,
          workspaceId: workspaceId, right: WorkspacePermission.manageSites);
    }
    final id = isNew ? 'site-${sites.length + 1}' : site.id;
    sites.removeWhere((s) => s.id == id);
    sites.add(
      Site(
        id: id,
        workspaceId: workspaceId,
        name: site.name,
        street: site.street,
        postalCode: site.postalCode,
        city: site.city,
        countryCode: site.countryCode,
        legalId: site.legalId,
        vatId: site.vatId,
        taxExemptionReason: site.taxExemptionReason,
        isDefault: site.isDefault,
        sortOrder: site.sortOrder,
      ),
    );
    siteWrites.add('${isNew ? 'new' : 'edit'}:${site.name}');
    return id;
  }

  @override
  Future<void> deleteSite(String siteId) async {
    leaveSite?.call(siteId);
    sites.removeWhere((s) => s.id == siteId && !s.isDefault);
    siteWrites.add('delete:$siteId');
  }

  @override
  Future<void> setMemberHomeSite(String memberId, String? siteId) async {
    // one's own site takes no right; taking a site away always works
    if (siteId != null) {
      demoRequireFeature(this, WorkspaceFeature.multiSite,
          right: memberId == myMember.id ? null : WorkspacePermission.manageSites);
    }
    homeSites[memberId] = siteId;
  }
}
