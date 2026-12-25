// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The second person at the till: null where the till cannot ask one; the app and the Demo wire theirs.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/till_second_person.dart';

/// Whom the till asks to approve a refund or a cash difference.
final tillSecondPersonPortProvider = Provider<TillSecondPersonPort?>((ref) => null);

/// What was decided alone at the till of [workspaceId] in [year], for its audit trail; read afresh each time.
Future<List<TillDecidedAlone>> tillDecidedAloneIn(WidgetRef ref, String workspaceId, int year) async =>
    await ref.read(tillSecondPersonPortProvider)?.decidedAlone(workspaceId, from: DateTime(year), until: DateTime(year + 1)) ?? const [];
