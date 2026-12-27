// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who may read or write what: the rights the migrations give to anon and
// authenticated, compared with those of a live installation.
//
// The contract of the functions, the policies and the version of the schema
// can all be right while one read right is missing on one column. A page then
// stays empty, and nothing else says why. Pure Dart: the app and the
// operator's command line ask the same question.
import 'doctor_finding.dart';
import 'instance_policy_parser.dart';

/// Where the generated list of rights lives.
const String instanceGrantsAssetPath = 'assets/instance/grants.txt';

/// The rights of the generated file, one `<table>[.<column>] <role> <right>`
/// each: written like the list of the policies, so read like it.
Set<String> parseInstanceGrants(String text) => parseInstancePolicies(text);

/// The question an installation is asked: one row for each right.
///
/// Word for word the statement of `scripts/public_grants.sql`, which writes
/// [instanceGrantsAssetPath]; the reasons stand there. Two texts would answer
/// differently one day, and every difference would be reported as a fault of
/// the server.
const String publicGrantsSql = r'''
with relations as (
  select c.oid, c.relname::text as name, c.relacl
    from pg_catalog.pg_class c
   where c.relnamespace = 'public'::pg_catalog.regnamespace
     and c.relkind in ('r', 'p', 'v', 'm', 'f')
     and not exists (select 1 from pg_catalog.pg_depend d
                      where d.classid = 'pg_catalog.pg_class'::pg_catalog.regclass
                        and d.objid = c.oid and d.deptype = 'e')
), roles as (
  select r.oid, r.rolname::text as name
    from pg_catalog.pg_roles r where r.rolname in ('anon', 'authenticated')
), on_relations as (
  select distinct t.oid, t.name, r.name as role, a.privilege_type as granted
    from relations t
   cross join lateral pg_catalog.aclexplode(t.relacl) a
    join roles r on a.grantee in (0, r.oid)
   where a.privilege_type in ('SELECT', 'INSERT', 'UPDATE', 'DELETE')
), on_columns as (
  select distinct t.oid, t.name || '.' || c.attname as name, r.name as role,
         a.privilege_type as granted
    from relations t
    join pg_catalog.pg_attribute c
      on c.attrelid = t.oid and c.attnum > 0 and not c.attisdropped
   cross join lateral pg_catalog.aclexplode(c.attacl) a
    join roles r on a.grantee in (0, r.oid)
   where a.privilege_type in ('SELECT', 'INSERT', 'UPDATE')
     and not exists (select 1 from on_relations o
                      where o.oid = t.oid and o.role = r.name
                        and o.granted = a.privilege_type)
), lines as (
  select (name || ' ' || role || ' ' || lower(granted)) collate "C" as line from on_relations
  union all
  select (name || ' ' || role || ' ' || lower(granted)) collate "C" from on_columns
)
select line from lines order by line;
''';

/// Compares the rights of a live installation with [expected], in both
/// directions: a right the migrations give and the server lacks, and a right
/// the server has and no migration gives. Each is an alarm of its own.
List<DoctorFinding> checkGrantDrift(
  List<Map<String, Object?>> rows,
  Set<String> expected,
) {
  if (expected.isEmpty) {
    return const [
      DoctorFinding.typed(
        DoctorLevel.warn,
        DoctorWords.grants,
        facts: [GrantCheck.skipped],
      ),
    ];
  }
  // the question has one column: the right itself
  final live = {
    for (final row in rows)
      for (final right in row.values)
        if ('${right ?? ''}'.trim() case final line when line.isNotEmpty) line,
  };
  // An installation always gives some right: without one the question was not
  // answered, and "everything is missing" would be the wrong thing to say.
  if (live.isEmpty) {
    return const [
      DoctorFinding.typed(
        DoctorLevel.alarm,
        DoctorWords.grants,
        facts: [GrantCheck.unanswered],
      ),
    ];
  }
  final missing = expected.difference(live).toList()..sort();
  final additional = live.difference(expected).toList()..sort();
  return [
    if (missing.isEmpty && additional.isEmpty)
      DoctorFinding.typed(
        DoctorLevel.ok,
        DoctorWords.grants,
        count: live.length,
        facts: [GrantCheck.match, live.length],
      ),
    if (missing.isNotEmpty)
      DoctorFinding.typed(
        DoctorLevel.alarm,
        DoctorWords.grants,
        count: missing.length,
        facts: [GrantCheck.missing, missing.join(', ')],
      ),
    if (additional.isNotEmpty)
      DoctorFinding.typed(
        DoctorLevel.alarm,
        DoctorWords.grants,
        count: additional.length,
        facts: [GrantCheck.additional, additional.join(', ')],
      ),
  ];
}
