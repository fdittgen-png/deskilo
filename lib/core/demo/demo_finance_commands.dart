// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/money/application/finance_selection_commands.dart';
import '../../features/money/providers/finance_selection_provider.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../session/session_source.dart';
import 'data/workspace_repository.dart' show FakeWorkspaceMembership;
import 'demo_fixture.dart';
import 'demo_space_routing.dart' show kDemoInstallationId;
import 'demo_spaces.dart';

/// A personal finance command keeps the chosen Demo store through dialogs.
Override demoFinanceCommands(DemoFixture fixture) =>
    financeWorkspaceEntryProvider.overrideWith((ref) {
      final principal = ref.watch(sessionStateProvider).value;
      return (target) async {
        if (target.installationId != kDemoInstallationId) return null;
        final key = DemoSpaceKey.values
            .where((k) => k.id == target.workspaceId)
            .singleOrNull;
        if (key == null) return null;
        final space = fixture.space(key);
        final member = await space.workspaces.fetchMyMember(target.workspaceId);
        bool current() =>
            ref.mounted &&
            ref.read(sessionStateProvider).value == principal &&
            member != null &&
            space.workspaces.memberOf(member.id) != null;
        if (!current()) return null;
        return FinanceCommandTarget(
          target: target,
          memberId: member!.id,
          currency: key.currency,
          commands: space.money.accountCommands,
          gateway: space.money.paymentGateway,
          isCurrent: current,
          release: () {},
          open: () async {
            if (!current()) return false;
            await ref
                .read(activeWorkspaceIdProvider.notifier)
                .select(target.workspaceId);
            return current();
          },
        );
      };
    });

/// #4165 — a billing subject the Demo account reaches through a billing
/// access (the Demo seed's grants, read by the overview): the Demo store's
/// commands for that subject, never a membership. The store refuses
/// invoices that are not the subject's (DKC02), as the server does.
Override demoBilledFinanceCommands(DemoFixture fixture) =>
    financeBilledEntryProvider.overrideWith((ref) {
      final principal = ref.watch(sessionStateProvider).value;
      return (target, {required subjectId, required businessName, required currency}) async {
        if (target.installationId != kDemoInstallationId) return null;
        final key = DemoSpaceKey.values.where((k) => k.id == target.workspaceId).singleOrNull;
        if (key == null) return null;
        final space = fixture.space(key);
        bool current() => ref.mounted && ref.read(sessionStateProvider).value == principal;
        if (!current()) return null;
        return FinanceCommandTarget(
          target: target,
          memberId: subjectId,
          businessName: businessName,
          currency: currency,
          commands: space.money.accountCommands,
          gateway: space.money.paymentGateway,
          isCurrent: current,
          release: () {},
          open: () async => false,
        );
      };
    });
