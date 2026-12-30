-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_values_purge()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_batches uuid[];
  v_lines integer;
begin
  -- a file somebody works on at this moment waits for the next day
  select array_agg(x.id) into v_batches
    from (select b.id from public.take_on_batches b
           where b.emptied_at is null and not public.business_at_rest(b.workspace_id)
             and coalesce(b.values_since, b.brought_at) < now() - make_interval(days => (public.setting_value(b.workspace_id, 'take_on.keep_days') #>> '{}')::int)
             for update skip locked) x;
  update public.take_on_rows r
     set data = null, remarks = null,
         refusal = (select jsonb_object_agg(e.key, e.value) from jsonb_each(r.refusal) e where e.key in ('code', 'field', 'reason', 'line'))
   where r.batch_id = any (v_batches);
  get diagnostics v_lines = row_count;
  update public.take_on_batches set emptied_at = now() where id = any (v_batches);
  return v_lines;
end;
$function$
