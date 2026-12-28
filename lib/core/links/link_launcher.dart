// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../trace/trace_logger.dart';

part 'link_launcher.g.dart';

/// Opens [Uri] outside the app; resolves to false when no handler took it.
typedef LinkLauncher = Future<bool> Function(Uri uri);

/// Whether the answer of a [LinkLauncher] can be believed. A browser says that a page opened also when it blocked it.
final linkAnswerKnownProvider = Provider<bool>((_) => !kIsWeb, name: 'linkAnswerKnownProvider');

/// Injectable seam over `launchUrl` so widget tests can capture the exact
/// external link the app would open (#224) — the deep-link twin of the
/// share seam. Launch failures are traced HERE, once, instead of every
/// call site wrapping its own try/catch (formerly duplicated by the
/// PayPal link and the online-payment approval launch).
@Riverpod(keepAlive: true)
LinkLauncher linkLauncher(Ref ref) => (uri) async {
      try {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      } on Object catch (e, st) {
        // OAuth return URLs carry one-time credentials. Platform exceptions
        // can repeat the entire URL, so neither belongs in a diagnostic.
        debugPrint('link launch failed (${e.runtimeType})\n$st');
        TraceLogger.instance
            .error('links', 'link launch failed', error: e.runtimeType, stackTrace: st);
        return false;
      }
    };
