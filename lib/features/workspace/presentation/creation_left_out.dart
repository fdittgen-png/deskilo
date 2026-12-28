// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that was just created from a configuration did not get, said before its setup guide opens.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../application/local_needs.dart';
import '../domain/configuration_refusal.dart';
import '../providers/workspace_providers.dart';
import 'widgets/configuration_refusals_dialog.dart';

/// Says what stayed out of [workspaceId] and what is still to be done, once the person created it from the configuration
/// [templateId]; nothing without a configuration, or where all of it arrived. A list that cannot be read holds nothing
/// back: the business stands by then.
Future<void> sayWhatStayedOut(BuildContext context, WidgetRef ref, String workspaceId, String? templateId) async {
  if (templateId == null) return;
  var refused = const <ConfigurationRefusal>[];
  try {
    refused = await ref.read(workspaceStartProvider).leftOutOf(workspaceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'what a configuration left out not read', error: e, stackTrace: st);
  }
  final needs = await teachersToChoose(ref, templateId);
  if (!context.mounted) return;
  // No way to the pages from here: the business is not entered yet, and its setup guide comes next.
  await showConfigurationRefusals(context, refused, ConfigurationOrigin.template, needs: needs, open: false);
}
