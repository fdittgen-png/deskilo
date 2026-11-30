-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_definition_valid(p jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p is not null
     and jsonb_typeof(p) = 'object'
     and case p -> 'v'
           when '2'::jsonb then public.bi_report_valid(p)
           when '1'::jsonb then
                octet_length((p - 'metrics')::text) <= 2048
            and not exists (select 1 from jsonb_object_keys(p) k where k not in ('v', 'query', 'cards', 'metrics'))
            and jsonb_typeof(coalesce(p -> 'query', '{}'::jsonb)) = 'object'
            and not exists (
              select 1 from jsonb_each(coalesce(p -> 'query', '{}'::jsonb)) e
               where e.key not in ('grain', 'at', 'cmp', 'by', 'sort', 'view')
                  or jsonb_typeof(e.value) <> 'string'
                  or char_length(e.value #>> '{}') > 32)
            and jsonb_typeof(coalesce(p -> 'cards', '[]'::jsonb)) = 'array'
            and jsonb_array_length(coalesce(p -> 'cards', '[]'::jsonb)) <= 20
            and not exists (
              select 1 from jsonb_array_elements(coalesce(p -> 'cards', '[]'::jsonb)) c
               where jsonb_typeof(c) <> 'string'
                  or (c #>> '{}') !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
                  or char_length(c #>> '{}') > 64)
            and jsonb_typeof(coalesce(p -> 'metrics', '{}'::jsonb)) = 'object'
            and (select count(*) from jsonb_object_keys(coalesce(p -> 'metrics', '{}'::jsonb))) <= 20
            and not exists (
              select 1 from jsonb_each(coalesce(p -> 'metrics', '{}'::jsonb)) m
               where m.key !~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
                  or char_length(m.key) > 64
                  or jsonb_typeof(m.value) <> 'number'
                  or (m.value #>> '{}') !~ '^[1-9][0-9]?$')
           else false end;
$function$
