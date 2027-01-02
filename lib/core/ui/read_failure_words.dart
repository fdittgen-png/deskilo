// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that puts the failure of a read into words: every banner, sheet and message that says why something
// could not be read takes its icon and its text here.
import 'dart:async' show DeferredLoadException;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../browser/page_reload.dart';
import '../cache/read_failure.dart';
import '../failure/problem_report.dart';
import '../looking_around/look_refusals.dart';
import '../trace/support_number.dart';

/// The icon and the text for the read that failed with [error].
///
/// [classifyReadFailure] decides whether a kept answer may stand in, and counts a read that ran out of time with a
/// broken connection. For a person the two differ: the network is fine and asking again often helps, so it has words of
/// its own.
({IconData icon, String text}) readFailureWords(AppLocalizations l10n, Object error) =>
    switch (classifyReadFailure(error)) {
      // a part of a made-up business that is not shown to a visitor
      _ when lookRefusalText(l10n, error) != null => (icon: Icons.visibility_off_outlined, text: lookRefusalText(l10n, error)!),
      // a part of the web app that did not arrive because the browser is offline
      _ when error is DeferredLoadException && !pageIsOnline() => (icon: Icons.cloud_off_outlined, text: l10n.readStateOffline),
      _ when readTookTooLong(error) => (icon: Icons.hourglass_disabled_outlined, text: l10n.readStateTooLong),
      ReadFailure.transient => (icon: Icons.cloud_off_outlined, text: l10n.readStateOffline),
      ReadFailure.denied => (icon: Icons.lock_outline, text: l10n.readStateDenied),
      // nothing more can be said of it, so it names the number its line in the log is found by
      ReadFailure.other => (
        icon: Icons.error_outline,
        text: withSupportNumber(l10n, l10n.readStateFailed, supportNumberOf(error)),
      ),
    };
