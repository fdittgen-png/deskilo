// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The icon a business chose, for the pages that know only which installation named it: the bookings and the classes of
// every server the person is linked with stand in one list there.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/ui/business_icon.dart';
import '../features/workspace/presentation/widgets/workspace_avatar.dart';
import '../features/workspace/providers/operation_context_providers.dart';

/// Puts the chosen icon in the place of the plain letters.
final Override businessIconFromApp = businessIconOfProvider.overrideWithValue(
  ({required id, required name, required installation, required size}) => Consumer(
    builder: (context, ref, _) => BusinessFace(
      id: id,
      name: name,
      // the installation the person is signed in to, as it names itself; false until it has
      here: ref.watch(personalContextProvider).value?.homeInstallationId == installation,
      size: size,
    ),
  ),
);
