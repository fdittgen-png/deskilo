// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The doctor's question about a business that moved to another server and is here again, because somebody restored a backup:
// two servers would hold it, and work entered here would be missing there. Pure Dart, as every check of the doctor.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'doctor_finding.dart';

/// The businesses that came back, in one text cell; null where the schema predates the question. The names go as base64: the
/// cell comes out of XML, which would write an ampersand differently.
const String movedBackSql = '''
select case when to_regprocedure('public.businesses_back()') is null then null
       else (xpath('/row/j/text()', query_to_xml('select encode(convert_to(coalesce(jsonb_agg(jsonb_build_object(
         ''name'', b.name, ''address'', b.address, ''at_rest'', b.at_rest) order by b.name), ''[]'')::text, ''UTF8''), ''base64'') as j
         from public.businesses_back() b', false, true, '')))[1]::text
       end as back;
''';

/// One finding for each business that came back: its name, the address where it lives now, and whether it is at rest here
/// already. Nothing when there is none, and nothing on a server older than the question: there no old records are deleted.
List<DoctorFinding> checkMovedBack(List<Map<String, Object?>> rows) {
  final cell = rows.isEmpty ? null : JsonReader.of(rows.first, context: 'the businesses that came back').stringOrNull('back');
  if (cell == null) return const [];
  final found = jsonDecode(utf8.decode(base64.decode(cell.replaceAll(RegExp(r'\s'), '')))) as List<Object?>;
  return [
    for (final one in found.map((e) => JsonReader.of(e, context: 'a business that came back')))
      DoctorFinding.typed(
        DoctorLevel.warn,
        DoctorWords.movedBack,
        facts: [one.string('name'), one.string('address'), one.boolOr('at_rest', fallback: false)],
      ),
  ];
}
