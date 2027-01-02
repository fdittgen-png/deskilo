// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an app that is already on people's devices asks of me-api, and whether today's contract still answers it.
import 'render.dart';

/// What `contracts/consumer/releases/<tag>.json` keeps under `me`: each operation of the app with its address and its fields.
Map<String, Object?> releasedMeOperations(MeContract contract) => {
  for (final MapEntry(key: id, value: op) in contract.entries)
    if (op['own'] != null)
      id: {
        'at': '${op['method']} ${op['path']}',
        'fields': {
          for (final MapEntry(key: name, value: f) in (op['input']! as Map).entries)
            if ((f as Map)['apps_only'] != true) name: {...f}..remove('own_only'),
        },
      },
};

/// Whether everything an app may have sent as [was] is still taken as [now].
bool _takes(Map<Object?, Object?> now, Map<Object?, Object?> was) {
  num of(Map<Object?, Object?> f, String key, num otherwise) => f[key] as num? ?? otherwise;
  return now['type'] == was['type'] &&
      (now['list'] == null) == (was['list'] == null) &&
      of(now, 'list', 0) >= of(was, 'list', 0) &&
      of(now, 'maxLength', 500) >= of(was, 'maxLength', 500) &&
      of(now, 'min', double.negativeInfinity) <= of(was, 'min', double.negativeInfinity) &&
      of(now, 'max', double.infinity) >= of(was, 'max', double.infinity) &&
      (now['values'] as List? ?? const []).toSet().containsAll(was['values'] as List? ?? const []);
}

/// One sentence for each request of a [released] app that today's contract no longer answers.
List<String> brokenForReleased(Map<String, Object?> released, MeContract contract) {
  final now = releasedMeOperations(contract);
  return [
    for (final MapEntry(key: id, value: was) in released.entries)
      if ((now[id], was) case ({'at': final at, 'fields': final Map<Object?, Object?> fields}, {'at': final wasAt, 'fields': final Map<Object?, Object?> wasFields})) ...[
        if (at != wasAt) '$id has another address',
        for (final MapEntry(key: name, value: f) in wasFields.entries)
          if (!fields.containsKey(name))
            '$id does not know $name any more'
          else if (!_takes(fields[name] as Map, f as Map))
            '$id takes less in $name than before',
        for (final MapEntry(key: name, value: f) in fields.entries)
          if ((f as Map)['required'] == true && (wasFields[name] as Map?)?['required'] != true) '$id needs $name now',
      ] else
        '$id is gone',
  ];
}
