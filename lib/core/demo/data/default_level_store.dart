// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/plan/providers/default_level_controller.dart';

/// In-memory [DefaultLevelStore] so tests never touch SharedPreferences
/// platform channels (fakes over mocks).
class InMemoryDefaultLevelStore implements DefaultLevelStore {
  /// workspaceId → stored level id.
  final values = <String, String>{};
  int writes = 0;

  @override
  Future<String?> read(String workspaceId) async => values[workspaceId];

  @override
  Future<void> write(String workspaceId, String? levelId) async {
    if (levelId == null) {
      values.remove(workspaceId);
    } else {
      values[workspaceId] = levelId;
    }
    writes++;
  }
}
