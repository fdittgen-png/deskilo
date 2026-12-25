-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_undo_v1(p_workspace uuid, p_batch uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches := public.take_on_batch_held(p_workspace, p_batch, true);
  v_rows uuid[];
  v_records uuid[];
  v_used jsonb := '{"in_use_count": 0, "in_use": []}';
begin
  if b.state = 'undone' then return public.take_on_answer(b.id) || v_used; end if;
  if b.state = 'staged' and not exists (select 1 from public.take_on_rows
                                         where batch_id = b.id and verdict = 'accepted' and record_id is not null) then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "nothing_written"}'::jsonb, 'nothing of this file was written');
  end if;
  if b.state <> 'undoing' then
    v_used := public.take_on_in_use(b);
    if (v_used ->> 'in_use_count')::int > 0 then return public.take_on_answer(b.id) || v_used; end if;
  end if;
  select array_agg(x.id), array_agg(x.record_id) into v_rows, v_records
    from (select id, record_id from public.take_on_rows
           where batch_id = b.id and verdict = 'accepted' and record_id is not null order by line limit 200) x;
  perform public.take_on_hold(b.kind, v_records);
  v_used := public.take_on_in_use(b, coalesce(v_rows, '{}'));
  if (v_used ->> 'in_use_count')::int > 0 then
    update public.take_on_batches set state = 'applying' where id = b.id;
    return public.take_on_answer(b.id) || v_used;
  end if;
  perform public.take_on_take_back(b, v_rows);
  update public.take_on_batches
     set state = case when exists (select 1 from public.take_on_rows
                                    where batch_id = b.id and verdict = 'accepted' and record_id is not null)
                      then 'undoing' else 'undone' end
   where id = b.id;
  return public.take_on_answer(b.id) || v_used;
end;
$function$
