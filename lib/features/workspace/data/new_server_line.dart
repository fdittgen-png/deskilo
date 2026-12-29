// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads the line of text a new server gave out for one business, by the rules of the server that will be told of it.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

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
  final Map<String, String> fields;
  try {
    final line = JsonReader.of(jsonDecode(text.trim()), context: 'line of a new server');
    if (line.integer('format') != 1) return refused;
    fields = {for (final name in _names) name: line.string(name)};
  } on Exception catch (_, st) {
    // without the error, which can repeat the pasted text
    TraceLogger.instance.log(TraceLevel.info, 'instance', 'the pasted text is not the line of a new server', stackTrace: st);
    return refused;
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
