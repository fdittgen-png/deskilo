// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/nfc/nfc_uid_reader.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';

/// Owner RFID/NFC configuration (0046): the workspace toggle for badge
/// check-in plus this device's NFC status. Card registration itself lives
/// per member in Members & plans — this is the on/off + diagnostics.
class NfcConfigScreen extends ConsumerStatefulWidget {
  const NfcConfigScreen({super.key});

  @override
  ConsumerState<NfcConfigScreen> createState() => _NfcConfigScreenState();
}

class _NfcConfigScreenState extends ConsumerState<NfcConfigScreen> {
  /// null = still checking this device's NFC.
  NfcStatus? _deviceStatus;

  @override
  void initState() {
    super.initState();
    unawaited(_checkDevice());
  }

  Future<void> _checkDevice() async {
    final status = await ref.read(nfcUidReaderProvider).status();
    if (mounted) setState(() => _deviceStatus = status);
  }

  Future<void> _toggle(Workspace workspace, bool value) async {
    final l10n = context.l10n;
    // #963 — only this switch is written; the server merges it. The
    // former full map, built from the EFFECTIVE set, switched off every
    // feature a parent was holding back.
    final flags = {
      for (final entry in featureFlagsToggleDelta(
        feature: WorkspaceFeature.nfcBadges,
        value: value,
      ).entries)
        entry.key.dbKey: entry.value,
    };
    if (!await runGuarded(
      context,
      domain: 'workspace',
      message: 'nfc feature toggle failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(workspaceRepositoryProvider)
          .setFeatureFlags(workspace.id, flags),
    )) {
      return;
    }
    ref.invalidate(myWorkspacesProvider);
    await ref.read(myWorkspacesProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final enabled = features.contains(WorkspaceFeature.nfcBadges);
    final device = _deviceStatus;
    // Precomputed (lint: no literals inside Text with interpolation).
    final deviceLine = switch (device) {
      null => l10n.nfcConfigChecking,
      NfcStatus.ready =>
        l10n.nfcConfigDeviceReady,
      NfcStatus.off => l10n.nfcConfigDeviceOff,
      NfcStatus.unsupported => l10n.nfcConfigDeviceUnavailable,
    };
    return Scaffold(
      appBar: pageBar(context, title: l10n.nfcConfigTitle),
      body: SectionedPage(
        id: 'nfc',
        sections: [
          PageSection(
            id: 'badges',
            title: l10n.nfcConfigSectionCheckIn,
            description: l10n.nfcConfigIntro,
            help: HelpDot(
              l10n.helpHintBadgesTopic,
              anchor: HelpAnchor.badgesNfc,
            ),
            children: [
              SwitchListTile(
                key: const ValueKey('nfc-feature-switch'),
                title: Text(l10n.nfcConfigEnable),
                subtitle: Text(l10n.nfcConfigEnableDesc),
                value: enabled,
                onChanged: workspace == null
                    ? null
                    : (v) => _toggle(workspace, v),
              ),
            ],
          ),
          // A diagnostic of the device in hand: whether it can read a card.
          PageSection(
            id: 'device',
            title: l10n.nfcConfigDeviceStatus,
            children: [
              ListTile(
                key: const ValueKey('nfc-device-status'),
                leading: Icon(
                  device == NfcStatus.ready
                      ? Icons.contactless_outlined
                      : Icons.mobile_off_outlined,
                  color: device == NfcStatus.ready
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                title: Text(deviceLine),
              ),
            ],
          ),
          // The business's kiosks, and where badge sign-in works.
          if (features.contains(WorkspaceFeature.kioskEnrolment))
            PageSection(
              id: 'kiosks',
              title: l10n.kioskDevicesTitle,
              children: [
                ListTile(
                  key: const ValueKey('nfc-kiosk-devices'),
                  leading: const Icon(Icons.tablet_android_outlined),
                  title: Text(l10n.kioskDevicesEntryHint),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => unawaited(context.push(Routes.badgeKiosks)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
