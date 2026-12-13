// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/auth_providers.dart';

/// The shortest PIN the app will store. Four is the familiar length and
/// the server rate-limits to 5 tries per 15 minutes per badge, which is
/// what actually makes a short PIN survivable — a PIN alone is not a
/// password, it is the second half of a credential whose first half is a
/// physical card.
const int _kBadgePinMinLength = 4;

/// Settings → "Sign-in PIN" (#662): the member's own half of badge
/// sign-in.
///
/// Its own file rather than another block in settings_screen.dart, which
/// sits exactly at its length budget — and because the whole row is one
/// self-contained piece of state (does a PIN exist?) that nothing else
/// on that screen reads.
///
/// Only ever the SIGNED-IN member's PIN. There is no admin path here and
/// none on the server either: an owner who could set a member's PIN
/// could sign in as them, and every check-in that followed would carry
/// the member's name.
class BadgePinTile extends ConsumerStatefulWidget {
  const BadgePinTile({super.key});

  @override
  ConsumerState<BadgePinTile> createState() => _BadgePinTileState();
}

class _BadgePinTileState extends ConsumerState<BadgePinTile> {
  late Future<bool> _hasPin = ref.read(authRepositoryProvider).hasBadgePin();

  void _refresh() => setState(() {
        _hasPin = ref.read(authRepositoryProvider).hasBadgePin();
      });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<bool>(
      future: _hasPin,
      builder: (context, snapshot) {
        // While it loads, say nothing about whether a PIN exists rather
        // than guessing — "No PIN yet" that flips to "PIN set" a moment
        // later reads as if the tap did something.
        final has = snapshot.data;
        return ListTile(
          key: const ValueKey('settings-badge-pin'),
          leading: const Icon(Icons.pin_outlined),
          title: Text(l10n.badgePinSectionTitle),
          subtitle: Text(
            has == null
                ? ''
                : has
                    ? (l10n.badgePinSet)
                    : (l10n.badgePinNotSet),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: has == null ? null : () => _open(context, l10n, has: has),
        );
      },
    );
  }

  Future<void> _open(
    BuildContext context,
    AppLocalizations l10n, {
    required bool has,
  }) async {
    final changed = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BadgePinSheet(hasPin: has),
    );
    if (changed == true) _refresh();
  }
}

class _BadgePinSheet extends ConsumerStatefulWidget {
  const _BadgePinSheet({required this.hasPin});

  final bool hasPin;

  @override
  ConsumerState<_BadgePinSheet> createState() => _BadgePinSheetState();
}

class _BadgePinSheetState extends ConsumerState<_BadgePinSheet> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save(AppLocalizations l10n) async {
    // Both checks are client-side ONLY because they are about typing,
    // not about security: the server enforces the length too, and a PIN
    // that reached it from anywhere else would still be refused.
    if (_pin.text.length < _kBadgePinMinLength) {
      setState(() => _error = l10n.badgePinTooShort(_kBadgePinMinLength));
      return;
    }
    if (_pin.text != _confirm.text) {
      setState(() =>
          _error = l10n.badgePinMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).setBadgePin(_pin.text);
    } on Object catch (e, st) {
      // #1086 — `_busy` was only ever cleared by the pop, so a failure
      // here left the spinner up and the button disabled for good.
      TraceLogger.instance.warn(
        'auth',
        'badge PIN save failed',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      // #3091 — the server's minimum is a setting: its refusal names it.
      final shortBy = RegExp(r'PIN must be (\d+) to 8').firstMatch('$e');
      setState(() {
        _busy = false;
        _error = shortBy == null
            ? l10n.badgePinSaveFailed
            : l10n.badgePinTooShort(int.parse(shortBy.group(1)!));
      });
      return;
    }
    if (!mounted) return;
    AppSnack.success(context, l10n.badgePinSaved);
    Navigator.of(context).pop(true);
  }

  Future<void> _clear(AppLocalizations l10n) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).clearBadgePin();
    } on Object catch (e, st) {
      // #1086 — see [_save].
      TraceLogger.instance.warn(
        'auth',
        'badge PIN clear failed',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.badgePinSaveFailed;
      });
      return;
    }
    if (!mounted) return;
    AppSnack.success(
      context,
      l10n.badgePinCleared,
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.hasPin
                ? (l10n.badgePinChangeAction)
                : (l10n.badgePinSetAction),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.badgePinExplain,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          _field(
            key: const ValueKey('badge-pin-new'),
            controller: _pin,
            label: l10n.badgePinNewLabel,
          ),
          const SizedBox(height: AppSpacing.md),
          _field(
            key: const ValueKey('badge-pin-confirm'),
            controller: _confirm,
            label: l10n.badgePinConfirmLabel,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              key: const ValueKey('badge-pin-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            key: const ValueKey('badge-pin-save'),
            onPressed: _busy ? null : () => _save(l10n),
            child: Text(MaterialLocalizations.of(context).saveButtonLabel),
          ),
          if (widget.hasPin)
            TextButton(
              key: const ValueKey('badge-pin-clear'),
              onPressed: _busy ? null : () => _clear(l10n),
              child: Text(l10n.badgePinClearAction),
            ),
        ],
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
  }) =>
      TextField(
        key: key,
        controller: controller,
        obscureText: true,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      );
}
