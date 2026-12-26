// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the timer of a member is kept on the device: under whose name, and as which text.
import 'dart:convert';

import '../../../core/backend/auth_secret_store.dart';
import '../../../core/storage/device_store.dart';
import '../domain/time_draft.dart';

/// Where the drafts of [account] in [workspace] on [server] are kept, encrypted. Another account of the device asks for
/// another entry and learns nothing of this one.
DeviceStore timeDraftStore(
  AuthSecretStore secrets, {
  required String server,
  required String workspace,
  required String account,
}) {
  final entry = 'time.drafts.$server.$workspace.$account';
  return SecureDeviceStore(secrets, entry: entry, group: entry);
}

/// The version of the text below; one this app does not know is not read.
const _version = 1;

/// [drafts] as the device keeps them.
String timeDraftsToText(TimeDrafts drafts) => jsonEncode({
  'v': _version,
  'drafts': [
    for (final d in [?drafts.running, ...drafts.unsaved])
      {
        'id': d.id,
        'start': d.start.toIso8601String(),
        'stop': ?d.stop?.toIso8601String(),
        'project': ?d.project,
        if (d.label.isNotEmpty) 'label': d.label,
        'refusal': ?d.refusal,
      },
  ],
});

/// The drafts [text] holds. It throws a [FormatException] for a text that is none of ours: another version, a draft without
/// a moment it began, one draft twice, or two that run.
TimeDrafts timeDraftsFromText(String text) {
  if (jsonDecode(text) case {'v': _version, 'drafts': final List<Object?> rows}) {
    final all = [for (final row in rows) _draftOf(row)];
    final running = [
      for (final d in all)
        if (d.stop == null) d,
    ];
    if (running.length > 1 || all.map((d) => d.id).toSet().length < all.length) {
      throw const FormatException('drafts that contradict each other');
    }
    return TimeDrafts(
      running: running.firstOrNull,
      unsaved: [
        for (final d in all)
          if (d.stop != null) d,
      ],
    );
  }
  throw const FormatException('no drafts of this version');
}

/// The draft one [row] of the text holds. One that is no draft makes the whole text unreadable: left out, the next change
/// would write over it.
TimeDraft _draftOf(Object? row) {
  if (row case {'id': final String id, 'start': final String start}) {
    final stop = row['stop'] as String?;
    return TimeDraft(
      id: id,
      start: DateTime.parse(start).toUtc(),
      stop: stop == null ? null : DateTime.parse(stop).toUtc(),
      project: row['project'] as String?,
      label: row['label'] as String? ?? '',
      refusal: row['refusal'] as String?,
    );
  }
  throw const FormatException('a draft without its start');
}
