// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4788 -- the installation console's caller address: which request header names a visitor's address for the
// per-visitor limit of the public availability read. The operator states it with the second factor; the server
// (1151) reads only that header and publishes the choice in its descriptor.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/mcp_onboarding.dart';
import '../../providers/assistant_setup_providers.dart';

/// The three headers, the stored one chosen; a choice is written through [change] while [enabled].
class InstanceCallerAddressSection extends ConsumerStatefulWidget {
  const InstanceCallerAddressSection({
    super.key,
    required this.enabled,
    required this.change,
  });

  /// The second factor is confirmed and nothing else is being written.
  final bool enabled;
  final Future<void> Function(String message, Future<void> Function() action)
  change;

  @override
  ConsumerState<InstanceCallerAddressSection> createState() =>
      _InstanceCallerAddressSectionState();
}

class _InstanceCallerAddressSectionState
    extends ConsumerState<InstanceCallerAddressSection> {
  CallerAddressHeader? _stored;
  bool _read = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final stored = await ref
        .read(mcpOnboardingCommandsProvider)
        .callerAddressHeader();
    if (!mounted) return;
    setState(() {
      _stored = stored;
      _read = true;
    });
  }

  Future<void> _choose(CallerAddressHeader header) async {
    await widget.change(
      'caller address header failed',
      () => ref
          .read(mcpOnboardingCommandsProvider)
          .setCallerAddressHeader(header),
    );
    await _load();
  }

  static String _label(AppLocalizations l10n, CallerAddressHeader h) =>
      switch (h) {
        CallerAddressHeader.cloudflare => l10n.instanceCallerHeaderCloudflare,
        CallerAddressHeader.ownProxy => l10n.instanceCallerHeaderOwnProxy,
        CallerAddressHeader.none => l10n.instanceCallerHeaderNone,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final stored = _stored;
    return Column(
      key: const ValueKey('instance-caller-header'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.instanceCallerHeaderTitle,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.instanceCallerHeaderExplain,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (!_read)
          const SizedBox.shrink()
        else if (stored == null)
          Text(
            l10n.instanceCallerHeaderUnknown,
            key: const ValueKey('instance-caller-header-unknown'),
          )
        else
          SegmentedButton<CallerAddressHeader>(
            segments: [
              for (final h in CallerAddressHeader.values)
                ButtonSegment(
                  value: h,
                  label: Text(
                    _label(l10n, h),
                    key: ValueKey('instance-caller-header-${h.name}'),
                  ),
                ),
            ],
            selected: {stored},
            onSelectionChanged: widget.enabled
                ? (chosen) {
                    if (chosen.single != stored) {
                      unawaited(_choose(chosen.single));
                    }
                  }
                : null,
          ),
      ],
    );
  }
}
