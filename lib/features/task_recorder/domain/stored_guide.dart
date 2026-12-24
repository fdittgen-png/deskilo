// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_task_recording/task_guide.dart';

/// One guide of the library.
/// A guide of the library that this build cannot read: from another version,
/// or damaged. It is listed so its owner can delete it.
class UnreadableGuide {
  const UnreadableGuide({required this.id, this.createdAt});

  final String id;
  final DateTime? createdAt;
}

/// All that is kept in the library, newest first.
class GuideLibrary {
  const GuideLibrary({this.guides = const [], this.unreadable = const []});

  final List<StoredGuide> guides;
  final List<UnreadableGuide> unreadable;
}

class StoredGuide {
  const StoredGuide({required this.id, required this.guide, this.createdAt});

  final String id;
  final TaskGuide guide;
  final DateTime? createdAt;
}
