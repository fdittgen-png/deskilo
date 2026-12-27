-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_lines_v1(p_workspace uuid, p_batch uuid, p_filter text DEFAULT 'all'::text, p_after integer DEFAULT 0, p_limit integer DEFAULT 100)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches := public.take_on_batch_read(p_workspace, p_batch);
  v_limit integer := least(greatest(coalesce(p_limit, 100), 1), 1000);
  v_answer jsonb;
begin
  if p_filter is null or p_filter not in ('all', 'remarked', 'accepted', 'refused', 'known') then
    perform public.refuse('DKG11', '{"field": "filter", "reason": "unknown"}'::jsonb, 'the lines are all of them, those with a remark or those of one verdict');
  end if;
  with page as (
    select r as line_row, r.line, row_number() over (order by r.line) n
      from public.take_on_rows r
     where r.batch_id = b.id and r.line > coalesce(p_after, 0)
       and case p_filter when 'all' then true when 'remarked' then r.line in (select public.take_on_marked_lines(b.id)) else r.verdict = p_filter end
     order by r.line limit v_limit + 1
  )
  select jsonb_build_object('more', count(*) > v_limit, 'lines', coalesce(jsonb_agg(jsonb_build_object(
           'line', p.line, 'key', (p.line_row).key, 'data', (p.line_row).data, 'verdict', (p.line_row).verdict, 'refusal', (p.line_row).refusal,
           'record_id', (p.line_row).record_id, 'applied_at', (p.line_row).applied_at,
           -- a remark of before 1444 says neither what the record is nor how sure it is
           'remarks', (select coalesce(jsonb_agg(d.known || e || coalesce(public.person_record_named(b.workspace_id,
                                coalesce(e ->> 'kind', d.known ->> 'kind'), (e ->> 'record_id')::uuid), '{}'::jsonb) order by o), '[]'::jsonb)
                         from jsonb_array_elements(public.take_on_row_marks(p.line_row)) with ordinality m(e, o)
                         cross join lateral (select jsonb_build_object('relation', 'same', 'kind', rtrim(b.kind, 's'),
                           'strength', case e ->> 'alike' when 'email' then 'probably' else 'name_only' end) as known) d))
           order by p.line) filter (where p.n <= v_limit), '[]'::jsonb))
    into v_answer from page p;
  return v_answer;
end;
$function$
