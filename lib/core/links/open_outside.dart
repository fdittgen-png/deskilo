// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/context_l10n.dart';
import '../trace/trace_logger.dart';
import '../ui/app_snack.dart';
import 'link_launcher.dart';

/// Opens [uri] outside the app and tells the person when nothing took it. The address may hold a telephone number, an e-mail
/// address or a text, so neither it nor what a failure says about it reaches the trace: a fixed reason does, under [domain].
Future<void> openOutside(BuildContext context, WidgetRef ref, Uri uri, {required String domain}) async {
  final sorry = context.l10n.workspaceGenericError;
  var opened = false;
  try {
    opened = await ref.read(linkLauncherProvider)(uri);
  } on Object catch (e, st) {
    TraceLogger.instance.error(domain, 'link launch failed', error: e.runtimeType, stackTrace: st);
    if (context.mounted) AppSnack.error(context, sorry);
    return;
  }
  if (opened) return;
  TraceLogger.instance.error(domain, 'link launch failed', error: 'no app took the link');
  if (context.mounted) AppSnack.error(context, sorry);
}
