// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that was just created from a configuration did not get, said before its setup guide opens.
import 'package:flutter/material.dart';

import '../application/local_needs.dart';
import 'widgets/configuration_refusals_dialog.dart';

/// Says what stayed out and what is still to be done, or that the business is ready for its first goal, once [left] is
/// read; nothing where neither is known. Returns the page the person chose: it is opened once the business is entered.
Future<String?> sayWhatStayedOut(BuildContext context, Future<CreationLeftOut> left) async {
  final (:refused, :needs, :ready) = await left;
  if (!context.mounted) return null;
  return showConfigurationRefusals(context, refused, ConfigurationOrigin.template, needs: needs, ready: ready);
}
