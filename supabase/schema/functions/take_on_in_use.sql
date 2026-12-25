-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_in_use(p_batch take_on_batches, p_rows uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with asked as (
    select r.line, r.key, r.record_id from public.take_on_rows r
     where r.batch_id = p_batch.id and r.verdict = 'accepted' and r.record_id is not null
       and (p_rows is null or r.id = any (p_rows))
  ), there as (
    select array_agg(s.id) ids from public.take_on_standing(p_batch.kind, (select array_agg(record_id) from asked)) s
  ), used as (
    select x.record_id, jsonb_agg(x.used_by order by x.used_by collate "C") words
      from (select distinct u.record_id, u.used_by
              from there cross join lateral public.take_on_uses(p_batch.workspace_id, p_batch.kind, there.ids) u) x
     group by x.record_id
  ), named as (
    select a.line, a.key, a.record_id, u.words, row_number() over (order by a.line) n
      from asked a join used u on u.record_id = a.record_id
  )
  select jsonb_build_object('in_use_count', count(*), 'in_use', coalesce(jsonb_agg(jsonb_build_object(
           'line', line, 'key', key, 'record_id', record_id, 'used_by', words) order by line) filter (where n <= 200), '[]'::jsonb))
    from named;
$function$
