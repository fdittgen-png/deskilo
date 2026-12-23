// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3675 — the business's kiosks: this device (enrol it, or what it is
// enrolled as), where badge sign-in works (for whoever may change the
// settings), and every enrolled device with who enrolled it, when it was
// last used and a revoke. Holders of operateKiosk and owners (the route's
// guard; the server decides again).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/kiosk_credential_store.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/kiosk_device.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/kiosk_device_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/kiosk_signin_where_card.dart';
import '../widgets/kiosk_this_device_card.dart';

class KioskDevicesScreen extends ConsumerStatefulWidget {
  const KioskDevicesScreen({super.key});

  @override
  ConsumerState<KioskDevicesScreen> createState() => _KioskDevicesScreenState();
}

class _KioskDevicesScreenState extends ConsumerState<KioskDevicesScreen> {
  /// This device's enrolment, read again after every change of it.
  late Future<KioskCredential?> _held = _readHeld();

  Future<KioskCredential?> _readHeld() =>
      ref.read(kioskCredentialStoreProvider).read();

  void _heldChanged() {
    final next = _readHeld();
    setState(() {
      _held = next;
    });
  }

  Future<void> _revoke(String workspaceId, KioskDevice device) async {
    final l10n = context.l10n;
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.badgeRevoke),
        content: Text(l10n.kioskDeviceRevokeConfirm(device.name)),
        actions: [
          TextButton(
            key: const ValueKey('kiosk-revoke-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('kiosk-revoke-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.badgeRevoke),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'kiosk',
      message: 'kiosk revoke failed',
      errorText: l10n.kioskDeviceRevokeFailed,
      // The device in hand forgets its credential too.
      action: () => ref.read(kioskDeviceCommandsProvider).revoke(device.id),
    );
    ref.invalidate(kioskDevicesProvider(workspaceId));
    if (!mounted) return;
    _heldChanged();
    if (ok) AppSnack.success(context, l10n.kioskDeviceRevokeDone(device.name));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final mayConfigure = ref.watch(
      myPermissionsProvider.select((p) => p.contains(WorkspacePermission.workspaceSettings)),
    );
    // #4795 slice 3 -- a Records page: this device and where badge sign-in works above, the enrolled devices in a
    // table; a device is enrolled from its own card, so the bar has no "New"
    return MasterListPage(
      title: l10n.kioskDevicesTitle,
      intro: l10n.kioskDevicesIntro,
      actions: [HelpDot(l10n.helpHintBadgesTopic, anchor: HelpAnchor.badgesNfc)],
      table: workspace == null
          ? const LoadingView()
          : FutureBuilder<KioskCredential?>(
              future: _held,
              builder: (context, held) {
                final devices = ref.watch(kioskDevicesProvider(workspace.id));
                final settings = mayConfigure ? ref.watch(settingsSetProvider(workspace.id)).value : null;
                final enrolled = devices.recordRows.where((d) => !d.revoked).length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        // the two cards are paragraphs and a form: they keep the intro's line length
                        child: Align(
                          alignment: AlignmentDirectional.topStart,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                KioskThisDeviceCard(
                                  key: const ValueKey('kiosk-this-device'),
                                  workspaceId: workspace.id,
                                  held: held.data,
                                  onChanged: _heldChanged,
                                ),
                                if (settings != null && devices.hasValue) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  KioskSigninWhereCard(
                                    workspaceId: workspace.id,
                                    settings: settings,
                                    enrolledDevices: enrolled,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(l10n.kioskDevicesListTitle, style: Theme.of(context).textTheme.titleMedium),
                    Expanded(
                      child: _Devices(
                        read: devices,
                        thisOne: held.data?.deviceId,
                        onRetry: () => ref.invalidate(kioskDevicesProvider(workspace.id)),
                        onRevoke: (d) => unawaited(_revoke(workspace.id, d)),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// The enrolled devices as a records table: the device (this one marked), who enrolled it and when, and its last
/// use or its revocation; a device still enrolled is revoked from its row.
class _Devices extends ConsumerWidget {
  const _Devices({required this.read, required this.thisOne, required this.onRetry, required this.onRevoke});

  final AsyncValue<List<KioskDevice>> read;

  /// The device in hand, when it is enrolled.
  final String? thisOne;
  final VoidCallback onRetry;
  final void Function(KioskDevice device) onRevoke;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    String name(KioskDevice d) => thisOne == d.id ? '${d.name} · ${l10n.nfcConfigDeviceStatus}' : d.name;
    String enrolled(KioskDevice d) => d.enrolledBy.isEmpty
        ? l10n.kioskDeviceEnrolledOn(format.date(d.enrolledAt))
        : l10n.kioskDeviceEnrolledBy(d.enrolledBy, format.date(d.enrolledAt));
    String used(KioskDevice d) => switch ((d.revokedAt, d.lastUsedAt)) {
      (final DateTime at, _) => l10n.kioskDeviceRevokedOn(format.date(at)),
      (null, final DateTime at) => l10n.kioskDeviceLastUsed(format.date(at)),
      (null, null) => l10n.kioskDeviceNeverUsed,
    };
    List<RecordAction<KioskDevice>> actions(KioskDevice d) => [
      if (!d.revoked) RecordAction(id: 'revoke', label: l10n.badgeRevoke, icon: Icons.block_outlined, onRun: onRevoke),
    ];
    return RecordsTable<KioskDevice>(
      tableId: 'kiosk-devices',
      rows: read.recordRows,
      state: read.recordsState,
      error: read.error,
      onRetry: onRetry,
      keyOf: (d) => d.id,
      nameOf: (d) => d.name,
      searchText: (d) => '${d.name} ${d.enrolledBy}',
      onOpen: (_) {},
      empty: Center(child: Text(l10n.kioskDevicesEmpty, key: const ValueKey('kiosk-devices-empty'))),
      columns: [
        RecordColumn(
          id: 'device',
          label: l10n.kioskDevicesColumnDevice,
          flex: 3,
          hideable: false,
          sortKey: (d) => d.name.toLowerCase(),
          cell: (_, d) => KeyedSubtree(
            key: ValueKey('kiosk-device-${d.id}'),
            child: Text(name(d), overflow: TextOverflow.ellipsis),
          ),
        ),
        RecordColumn(id: 'enrolled', label: l10n.kioskDevicesColumnEnrolled, flex: 3, cell: (_, d) => Text(enrolled(d))),
        RecordColumn(
          id: 'used',
          label: l10n.kioskDevicesColumnUsed,
          flex: 2,
          sortKey: (d) => d.revokedAt ?? d.lastUsedAt ?? DateTime(0),
          cell: (_, d) => Text(used(d)),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, d) => RecordCard<KioskDevice>(
        key: ValueKey('kiosk-device-${d.id}'),
        row: d,
        title: name(d),
        subtitle: '${enrolled(d)} · ${used(d)}',
        actions: actions(d),
        keyOf: (a) => ValueKey('kiosk-device-${a.id}-${d.id}'),
      ),
    );
  }
}
