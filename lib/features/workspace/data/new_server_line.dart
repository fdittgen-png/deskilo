// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads the line of text a new server gave out for one business, by the rules of the server that will be told of it.
import 'dart:convert';

import '../../../core/backend/backend_endpoint.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/business_move.dart';

const _names = ['place', 'business', 'server', 'address', 'key', 'name', 'country', 'hand_back'];
final _id = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');
final _print = RegExp(r'^[0-9a-f]{64}$');
final _country = RegExp(r'^[A-Z]{2}$');

/// The place named in the pasted [text], or why it names none.
({NewServerPlace? place, PlaceTextProblem? problem}) readNewServerLine(String text) {
  const refused = (place: null, problem: PlaceTextProblem.notAPlace);
  final Object? json;
  try {
    json = jsonDecode(text.trim());
  } on FormatException catch (_, st) {
    // without the error, which repeats the pasted text
    TraceLogger.instance.log(TraceLevel.info, 'instance', 'the pasted line of a new server is not JSON', stackTrace: st);
    return refused;
  }
  if (json is! Map || json['format'] != 1) return refused;
  final fields = <String, String>{};
  for (final name in _names) {
    final value = json[name];
    if (value is! String) return refused;
    fields[name] = value;
  }
  final address = fields['address']!;
  final key = fields['key']!;
  final name = fields['name']!;
  if (!['place', 'business', 'server'].every((id) => _id.hasMatch(fields[id]!)) ||
      !_print.hasMatch(fields['hand_back']!) ||
      !_country.hasMatch(fields['country']!) ||
      name.isEmpty ||
      name.length > 200) {
    return refused;
  }
  if (Uri.tryParse(address)?.scheme != 'https') return (place: null, problem: PlaceTextProblem.notHttps);
  if (canonicalBackendUrl(address) != address || validateBackendEndpoint(address, key) != null) return refused;
  return (
    place: NewServerPlace(
      server: fields['server']!,
      address: address,
      key: key,
      name: name,
      country: fields['country']!,
      line: {'format': 1, ...fields},
    ),
    problem: null,
  );
}
