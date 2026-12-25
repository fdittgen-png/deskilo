-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_apply_v1(p_workspace uuid, p_batch uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches := public.take_on_batch_held(p_workspace, p_batch, true);
  v_rows uuid[];
  r public.take_on_rows;
  v_done record;
begin
  if b.state in ('undoing', 'undone') then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "undone"}'::jsonb, 'this file was taken back');
  end if;
  perform public.take_on_values_guard(b.id);
  if exists (select 1 from public.take_on_rows where batch_id = b.id and verdict is null) then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unchecked"}'::jsonb, 'some lines of this file are not checked yet');
  end if;
  select array_agg(x.id) into v_rows
    from (select id from public.take_on_rows
           where batch_id = b.id and verdict = 'accepted' and record_id is null order by line limit 200) x;
  perform public.take_on_known(b, v_rows);
  for r in select * from public.take_on_rows where id = any (v_rows) and verdict = 'accepted' order by line loop
    select * into v_done from public.take_on_run(r, true);
    update public.take_on_rows
       set verdict = case when v_done.refusal is null then 'accepted' else 'refused' end, refusal = v_done.refusal,
           record_id = v_done.made, applied_at = case when v_done.refusal is null then now() end
     where id = r.id;
  end loop;
  update public.take_on_batches
     set state = case when exists (select 1 from public.take_on_rows
                                    where batch_id = b.id and verdict = 'accepted' and record_id is null)
                      then 'applying' else 'applied' end
   where id = b.id;
  return public.take_on_answer(b.id);
end;
$function$
