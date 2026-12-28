// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that was just created from a configuration did not get, said before its setup guide opens.
import 'package:flutter/material.dart';

import '../application/local_needs.dart';
import 'widgets/configuration_refusals_dialog.dart';

/// Says what stayed out and what is still to be done, once [left] is read; nothing where all of it arrived.
Future<void> sayWhatStayedOut(BuildContext context, Future<CreationLeftOut> left) async {
  final (:refused, :needs) = await left;
  if (!context.mounted) return;
  // No way to the pages from here: the business is not entered yet, and its setup guide comes next.
  await showConfigurationRefusals(context, refused, ConfigurationOrigin.template, needs: needs, open: false);
}
