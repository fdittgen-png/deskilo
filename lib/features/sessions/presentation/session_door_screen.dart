// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/nfc/nfc_uid_reader.dart';
import '../../../core/scan/badge_capture.dart';
import '../../../core/scan/qr_scan_widget.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/session_door_commands.dart';
import '../providers/session_door_providers.dart';

/// The door of a business with sessions: the wall tablet reads a person's badge and the server checks them in to
/// their place in the session open for check-in now. The tablet sends the badge and words the answer; who the badge
/// belongs to, which session is open and the window are the server's. Shown alone on a studio's tablet, or opened
/// from the floor plan of a business with places too ([onBackToPlan]). The tablet's lockdown is the kiosk route's,
/// never this screen's, so closing the door over the plan cannot release it.
class SessionDoorScreen extends ConsumerStatefulWidget {
  const SessionDoorScreen({super.key, this.onBackToPlan});

  /// Returns to the floor plan; null when the door is the tablet's only screen.
  final VoidCallback? onBackToPlan;

  @override
  ConsumerState<SessionDoorScreen> createState() => _SessionDoorScreenState();
}

class _SessionDoorScreenState extends ConsumerState<SessionDoorScreen> {
  /// Bumped after every badge: a new capture for the next person, its field empty and its card reader restarted.
  int _attempt = 0;

  /// A badge is being sent; a second one waits until the answer is in, so one person is never checked in twice.
  bool _sending = false;

  /// Sends [badgeToken] and tells the person what happened: a greeting, the refusal by name, or that the answer was
  /// lost and the badge may be presented again.
  Future<void> _onBadge(String badgeToken) async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null || _sending) return;
    setState(() => _sending = true);
    final outcome = await ref
        .read(sessionDoorCommandsProvider)
        .checkIn(workspace.id, badgeToken: badgeToken);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _attempt++;
    });
    final l10n = context.l10n;
    switch (outcome) {
      case DoorCheckedIn(:final checkIn):
        final name =
            ref.read(memberNamesProvider).value?[checkIn.memberId] ?? '';
        unawaited(
          showAppDialog<void>(
            context: context,
            builder: (_) =>
                SessionDoorGreeting(title: l10n.kioskDoorCheckedIn, name: name),
          ),
        );
      case DoorRefused(:final reason, :final error):
        AppSnack.error(
          context,
          _refusalText(l10n, reason, error),
          replace: true,
        );
      case DoorLost():
        AppSnack.error(context, l10n.kioskDoorLost, replace: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final back = widget.onBackToPlan;
    // kept warm, so the greeting after a badge can name the person without waiting for a read
    ref.watch(memberNamesProvider);
    // canPop:false: the back gesture never leaves the tablet's screens; the plan is reached by its own button.
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: AppSpacing.lgAll,
              child: ConstrainedBox(
                // a door tablet is usually wide: the reader stays a form-sized column instead of a stretched line
                constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.how_to_reg_outlined,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      workspace?.name ?? '',
                      key: const ValueKey('kiosk-door-business'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      l10n.kioskDoorTitle,
                      key: const ValueKey('kiosk-door-title'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      l10n.kioskDoorPrompt,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_sending)
                      const LinearProgressIndicator(
                        key: ValueKey('kiosk-door-sending'),
                      ),
                    BadgeCapture(
                      key: ValueKey('kiosk-door-capture-$_attempt'),
                      reader: ref.read(nfcUidReaderProvider),
                      nfcEnabled: ref
                          .watch(enabledFeaturesSyncProvider)
                          .contains(WorkspaceFeature.nfcBadges),
                      scanBuilder: qrScanSupported
                          ? ref.read(qrScanWidgetBuilderProvider)
                          : null,
                      explainNoCamera: !qrScanSupported,
                      l10n: l10n,
                      onCode: _onBadge,
                    ),
                    if (back != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      TextButton.icon(
                        key: const ValueKey('kiosk-door-back'),
                        onPressed: back,
                        icon: const Icon(Icons.map_outlined),
                        label: Text(l10n.kioskDoorBackToPlan),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The words of a refusal at the door: the tablet's own, the badge's, nothing open, or the server's own sentence.
String _refusalText(AppLocalizations l10n, DoorRefusal reason, Object error) =>
    switch (reason) {
      DoorRefusal.tabletNotAllowed => l10n.kioskDoorTabletRefused,
      DoorRefusal.badgeUnknown => l10n.refusalSessionRosterBadgeUnknown,
      DoorRefusal.nothingOpen => l10n.refusalSessionRosterNoBooking,
      DoorRefusal.other =>
        knownRefusalText(l10n, error) ?? l10n.sessionRosterFailed,
    };

/// The greeting after a check-in at the door: who was checked in, big enough to notice a wrong badge, gone by itself
/// so the next person finds the reader free. Tap outside to close it sooner.
@visibleForTesting
class SessionDoorGreeting extends StatefulWidget {
  const SessionDoorGreeting({
    super.key,
    required this.title,
    required this.name,
  });

  final String title;

  /// The person's name; empty when the tablet does not know it yet (the title still says it worked).
  final String name;

  @override
  State<SessionDoorGreeting> createState() => _GreetingState();
}

class _GreetingState extends State<SessionDoorGreeting> {
  Timer? _dismiss;

  @override
  void initState() {
    super.initState();
    _dismiss = Timer(_greetingShownFor, () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _dismiss?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('kiosk-success-card'),
    icon: Icon(
      Icons.check_circle_outline,
      size: 44,
      color: Theme.of(context).colorScheme.primary,
    ),
    title: Text(widget.title),
    content: Text(
      widget.name,
      key: const ValueKey('kiosk-summary-name'),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge,
    ),
  );
}

/// How long the greeting stays before the door is free again: as long as the place kiosk's receipt, so both
/// surfaces of one tablet keep the same rhythm.
const Duration _greetingShownFor = Duration(seconds: 4);
