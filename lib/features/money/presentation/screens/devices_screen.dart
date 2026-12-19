// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 — Settings › Devices: a till board is read by its QR code (the camera, where there is one) or by the readable
// code beside it (typed). The code is read and checked here, a typo refused in words, and the board found is shown (its
// id, model and fingerprint, to compare with its screen).
// #4454 — the boards the business has, waiting for approval or connected, are listed first; for a board read from its
// QR code the owner chooses a till and is given the code that connects it (TillBoardRecord approves and removes).
// #4689 -- at the desk the boards are a table with the open board's record beside it; connecting one is a task.
// #5124 -- the found board's card and what it offers live in device_pairing_found.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/connected_boards_provider.dart';
import '../../../../core/devices/device_board.dart';
import '../../../../core/devices/device_code.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/scan/qr_scan_widget.dart';
import '../../../../core/scan/scan_camera_box.dart';
import '../../../../core/scan/scan_no_camera.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../l10n/app_localizations.dart';
import '../widgets/usb_boards_panel.dart';
import 'device_pairing_found.dart';
import 'till_board_list.dart';
import 'till_boards_table.dart';

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key, this.cameraAvailable, this.workspaceId, this.owner});

  /// Whether the camera scanner is offered; the platform decides when null (tests set it).
  final bool? cameraAvailable;

  /// The business and whether the person is its owner; the open business and its membership when null (tests set them).
  final String? workspaceId;
  final bool? owner;

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  /// #4689 -- the board whose record is open; null shows the table alone.
  final _open = ValueNotifier<String?>(null);

  void _close() => _open.value = null;

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  /// #4689 -- connecting a board is a task: a side panel at the desk, a sheet on a phone; the boards stay readable behind.
  Future<void> _connect({required bool camera, required String? workspaceId, required bool owner}) => showTask<void>(
    context,
    size: TaskSize.standard,
    sessionKey: ('device-connect', workspaceId),
    builder: (_) => _ConnectTask(camera: camera, workspaceId: owner ? workspaceId : null),
  );

  @override
  Widget build(BuildContext context) {
    final scope = ref.watch(deviceScopeProvider);
    final workspaceId = widget.workspaceId ?? scope.workspaceId;
    final owner = widget.owner ?? scope.owner;
    final read = workspaceId == null ? null : ref.watch(connectedTillBoardsProvider(workspaceId));
    final panes = ref.watch(paneWidthStoreProvider);
    return ValueListenableBuilder<String?>(
      valueListenable: _open,
      builder: (context, openId, _) => _page(context, workspaceId: workspaceId, owner: owner, read: read, panes: panes, openId: openId),
    );
  }

  /// The table, and the record of [openId] beside it at the desk or as the page below it.
  Widget _page(
    BuildContext context, {
    required String? workspaceId,
    required bool owner,
    required AsyncValue<List<TillBoard>>? read,
    required PaneWidthStore panes,
    required String? openId,
  }) {
    final l10n = context.l10n;
    final camera = widget.cameraAvailable ?? qrScanSupported;
    final open = read?.value?.where((b) => b.id == openId).firstOrNull; // empty-ok: a board no longer listed closes its record
    // Below a large window the open record is the page: its bar leads back.
    final asPage = open != null && !recordBesideList(context);
    final connect = asPage ? null : () => _connect(camera: camera, workspaceId: workspaceId, owner: owner);
    const connectKey = ValueKey('device-pairing-connect-open');
    // On a phone the worded main action has no room beside the title: it stands in the bar under the thumb.
    final connectBelow = WindowClass.of(context) == WindowClass.compact;
    final help = HelpDot(l10n.devicePairingTitle, anchor: HelpAnchor.settingsDevices);
    Widget record(TillBoard b) => TillBoardRecord(workspaceId: workspaceId!, board: b, owner: owner);
    return PopScope(
      // the platform's Back closes a record shown as the page before it leaves the page
      canPop: !asPage,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: asPage
            ? AppBar(
                leading: BackButton(key: const ValueKey('device-board-back'), onPressed: _close),
                title: PageTitle(l10n.devicePairingTitle),
                actions: [help],
              )
            : pageBar(
                context,
                title: l10n.devicePairingTitle,
                leading: PageBackButton.fallback(context),
                actions: [
                  if (connect != null && !connectBelow)
                    pageBarAction(key: connectKey, label: l10n.devicePairingConnect, onPressed: connect),
                  help,
                ],
              ),
        bottomNavigationBar: connect != null && connectBelow
            ? BottomActionBar(
                actions: [FilledButton(key: connectKey, onPressed: connect, child: Text(l10n.devicePairingConnect))],
              )
            : null,
        body: read == null
            ? const SizedBox.shrink()
            : Stack(
                fit: StackFit.expand,
                children: [
                  // The table stays built under a record shown as the page: its filter and scroll are there on the way back.
                  Offstage(
                    offstage: asPage,
                    child: ExcludeFocus(
                      excluding: asPage,
                      child: ListDetailScaffold(
                        id: 'till-boards',
                        paneStore: panes,
                        // #4906 -- the boards on this computer's cables, where it can host one, above the business's boards
                        list: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          UsbBoardsPanel(workspaceId: owner ? workspaceId : null),
                          Expanded(child: AsyncReadBody<List<TillBoard>>(
                            value: read,
                            onRetry: () => ref.invalidate(connectedTillBoardsProvider(workspaceId!)),
                            data: (boards) => TillBoardsTable(boards: boards, onOpen: (id) => _open.value = id),
                          )),
                        ]),
                        selected: asPage ? null : open?.id,
                        onClose: _close,
                        // the pane may outlive its record by the frames of its closing
                        detail: (context, id) => open == null || open.id != id
                            ? const SizedBox.shrink()
                            : SingleChildScrollView(padding: AppSpacing.gutterAll, child: record(open)),
                      ),
                    ),
                  ),
                  if (asPage)
                    Positioned.fill(
                      child: SingleChildScrollView(padding: AppSpacing.gutterAll, child: record(open)),
                    ),
                ],
              ),
      ),
    );
  }
}

/// #4689 -- the task that connects a board: its QR code scanned or its code typed, checked here, and the board found
/// shown with what the owner may do to connect it.
class _ConnectTask extends StatefulWidget {
  const _ConnectTask({required this.camera, required this.workspaceId});

  final bool camera;

  /// The business the owner connects the board to; null when the person is not its owner.
  final String? workspaceId;

  @override
  State<_ConnectTask> createState() => _ConnectTaskState();
}

class _ConnectTaskState extends State<_ConnectTask> {
  final _form = _PairingForm();

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: _form,
      builder: (context, _) => SheetShell(
        title: l10n.devicePairingConnect,
        children: [
          if (widget.camera) ...[
            Text(l10n.devicePairingScanHint),
            const FormGap.small(),
            SizedBox(
              height: 240,
              child: ScanCameraBox(
                cameraKey: const ValueKey('device-pairing-camera'),
                defaultFront: false,
                onCode: _form.read,
              ),
            ),
          ] else
            Text(scanNoCameraSentence(l10n), key: const ValueKey('device-pairing-no-camera')),
          const FormGap(),
          AppTextField(
            key: const ValueKey('device-pairing-code'),
            controller: _form.typed,
            label: l10n.devicePairingType,
            helper: l10n.devicePairingTypeHelper,
            error: switch (_form.refusal) {
              null => null,
              final r => _refusalText(l10n, r),
            },
            textInputAction: TextInputAction.done,
            onChanged: (_) => _form.edited(),
            onSubmitted: _form.read,
          ),
          const FormGap.small(),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              key: const ValueKey('device-pairing-check'),
              onPressed: () => _form.read(_form.typed.text),
              child: Text(l10n.devicePairingCheck),
            ),
          ),
          if (_form.found case final code?) ...[
            const FormGap.large(),
            // another board, or another QR of it, is checked anew: its card starts again
            DevicePairingFound(
              key: ValueKey((code.id, code.shortId, code.profile, code.firmware, code.secretHash, code.offerNonce)),
              code: code,
              workspaceId: widget.workspaceId,
            ),
          ],
        ],
      ),
    );
  }
}

String _refusalText(AppLocalizations l10n, DeviceCodeRefusal r) => switch (r) {
  DeviceCodeRefusal.length => l10n.devicePairingRefusedLength,
  DeviceCodeRefusal.alphabet => l10n.devicePairingRefusedAlphabet,
  DeviceCodeRefusal.check => l10n.devicePairingRefusedCheck,
  DeviceCodeRefusal.profile => l10n.devicePairingRefusedProfile,
};

/// The code being read: the typed text, and what the last scan or check found.
class _PairingForm extends ChangeNotifier {
  final typed = TextEditingController();
  DeviceCode? found;
  DeviceCodeRefusal? refusal;

  void read(String text) {
    switch (readDeviceCode(text)) {
      case DeviceCodeOk(:final code):
        found = code;
        refusal = null;
      case DeviceCodeRefused(:final reason):
        found = null;
        refusal = reason;
    }
    notifyListeners();
  }

  /// A refusal stays until the code is changed.
  void edited() {
    if (refusal == null) return;
    refusal = null;
    notifyListeners();
  }

  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }
}
