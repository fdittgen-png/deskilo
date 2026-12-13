// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/nfc/nfc_uid_reader.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/badge_sign_in.dart';
import '../../providers/auth_providers.dart';

/// Signing in by badge (#662): scan, then PIN, on one sheet.
///
/// One sheet, two steps — which is what the user asked for, and it is
/// not cosmetic. The scan is what lets the sheet ask "Your PIN?" instead
/// of asking a shared tablet's user to type an address in front of
/// whoever is in the room; the person is named once the PIN is right, or
/// at the scan on an enrolled kiosk of their business (#3675).
///
/// WHAT THIS SHEET REFUSES TO EXPLAIN. Every failure except a lockout
/// says the same sentence. An unknown card, a card whose owner never set
/// a PIN, a card nobody armed and a wrong PIN are indistinguishable from
/// here, because a sheet that told them apart would sort a stolen stack
/// of cards into real and fake for whoever is holding it. The server
/// keeps the same silence; this is the client half of one decision.
Future<void> showBadgeSignInSheet(
  BuildContext context, {
  String? scannedUid,
}) =>
    showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpacing.xl),
        child: _BadgeSignInSheet(scannedUid: scannedUid),
      ),
    );

class _BadgeSignInSheet extends ConsumerStatefulWidget {
  const _BadgeSignInSheet({this.scannedUid});

  /// A tag this sheet does not have to read itself, because the caller
  /// already did — a kiosk whose reader is always live, or a test, which
  /// has no reader at all. Given one, the sheet opens straight on the
  /// PIN step for whoever it identifies.
  final String? scannedUid;

  @override
  ConsumerState<_BadgeSignInSheet> createState() => _BadgeSignInSheetState();
}

class _BadgeSignInSheetState extends ConsumerState<_BadgeSignInSheet> {
  final _reader = NfcUidReader();
  final _pin = TextEditingController();
  final _pinFocus = FocusNode();

  /// The scanned tag, kept because step 2 must send it again — the
  /// server holds no session between the two calls, deliberately.
  String? _uid;
  BadgeIdentity? _who;
  BadgeSignInFailure? _failure;
  bool _busy = false;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    final preset = widget.scannedUid;
    if (preset != null) {
      unawaited(_onUid(preset));
    } else {
      unawaited(_scan());
    }
  }

  @override
  void dispose() {
    // Unawaited on purpose: dispose cannot await, and the reader is
    // built to survive a stop that is still in flight when the next
    // sheet starts one.
    unawaited(_reader.stop());
    _pin.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _failure = null;
      _reading = true;
    });
    final up = await _reader.startRead(onUid: _onUid);
    if (!mounted) return;
    // startRead reports whether a session is REALLY up. Showing the tap
    // icon over a dead reader is the failure this return value exists
    // to prevent.
    if (!up) {
      setState(() {
        _reading = false;
        _failure = BadgeSignInFailure.unavailable;
      });
    }
  }

  Future<void> _onUid(String uid) async {
    if (!mounted || _busy) return;
    // Fire-and-forget: closing the reader is cleanup, and the tag is
    // already in hand. Awaiting it stalls the whole sheet whenever the
    // platform is slow to answer — or never answers, which is exactly
    // what a device with no reader does, leaving the member looking at
    // "hold your badge" forever after a successful tap.
    unawaited(_reader.stop());
    setState(() {
      _busy = true;
      _uid = uid;
    });
    final result = await ref.read(authRepositoryProvider).identifyBadge(uid);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _reading = false;
      _who = result.value;
      _failure = result.failure;
    });
    if (result.ok) _pinFocus.requestFocus();
  }

  Future<void> _submit() async {
    final uid = _uid;
    if (uid == null || _pin.text.isEmpty) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final result = await ref
        .read(authRepositoryProvider)
        .signInWithBadge(uid: uid, pin: _pin.text);
    if (!mounted) return;
    if (result.ok) {
      // The session is already live; the router moves on its own.
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _failure = result.failure;
      // Clear the field either way. Leaving a rejected PIN on screen on
      // a shared tablet shows the next person a real member's guess.
      _pin.clear();
    });
  }

  /// Deliberately flat: every refusal reads the same. Only a lockout and
  /// an unreachable server differ, and neither tells a stranger anything
  /// about a card they are holding.
  String _failureText(AppLocalizations l10n) => switch (_failure!) {
        BadgeSignInFailure.locked => l10n.badgeSignInLocked,
        BadgeSignInFailure.unavailable => l10n.badgeSignInUnavailable,
        BadgeSignInFailure.refused => l10n.badgeSignInRefused,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final who = _who;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.badgeSignInTitle,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (who == null) ..._scanStep(l10n) else ..._pinStep(l10n, who),
          if (_failure != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              _failureText(l10n),
              key: const ValueKey('badge-signin-error'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            key: const ValueKey('badge-sign-in-sheet-sign-in-use-email'),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.badgeSignInUseEmail),
          ),
        ],
      ),
    );
  }

  List<Widget> _scanStep(AppLocalizations l10n) => [
        Icon(
          Icons.contactless_outlined,
          size: 64,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          _reading
              ? (l10n.badgeSignInTapPrompt)
              : (l10n.badgeSignInNoReader),
          key: const ValueKey('badge-signin-prompt'),
          textAlign: TextAlign.center,
        ),
        if (!_reading && _failure == BadgeSignInFailure.unavailable) ...[
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            key: const ValueKey('badge-signin-retry'),
            onPressed: _busy ? null : _scan,
            child: Text(l10n.badgeSignInRetry),
          ),
        ],
      ];

  List<Widget> _pinStep(AppLocalizations l10n, BadgeIdentity who) => [
        // The scan names nobody (GHSA-9525-vh85-5hjg), except on an enrolled
        // kiosk of the person's business, where the server gives the name
        // (#3675): the sheet greets with it when it is there.
        Text(
          who.displayName.isEmpty
              ? l10n.badgeSignInYourPin
              : l10n.badgeSignInHello(who.displayName),
          key: const ValueKey('badge-signin-hello'),
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          key: const ValueKey('badge-signin-pin'),
          controller: _pin,
          focusNode: _pinFocus,
          obscureText: true,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textAlign: TextAlign.center,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: l10n.badgeSignInPinLabel,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey('badge-signin-submit'),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.badgeSignInButton),
        ),
      ];
}
