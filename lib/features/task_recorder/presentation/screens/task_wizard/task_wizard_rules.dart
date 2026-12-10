// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the task wizard's rules, apart from the screen. No widget.
import 'dart:convert';

import 'package:deskilo_task_recording/task_guide.dart';

import '../../../../../core/trace/trace_logger.dart';
import '../../../guide/guide_codec.dart';

/// The guide a task file holds, or null: not UTF-8, not a guide file, or a guide that does not decode.
TaskGuide? guideInTaskFile(List<int> bytes) {
  try {
    final text = utf8.decode(bytes);
    if (!text.contains(taskGuideFormat)) return null;
    return decodeGuideText(text).guide;
  } on FormatException catch (e, st) { TraceLogger.instance.log(TraceLevel.info, 'task_recorder', 'task_wizard_screen: FormatException handled', error: e, stackTrace: st);
    return null;
  }
}
