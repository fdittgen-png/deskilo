-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_check_v1(p_workspace uuid, p_batch uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches;
  v_rows uuid[];
  r public.take_on_rows;
  v_refusal jsonb;
begin
  -- held until the end: two calls at once check one part of the file after the other, never the same lines
  select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace for update;
  if b.id is null then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unknown"}'::jsonb, 'this file is not known here');
  end if;
  perform public.take_on_guard(p_workspace, b.kind);
  select array_agg(x.id) into v_rows
    from (select id from public.take_on_rows where batch_id = b.id and verdict is null order by line limit 200) x;
  update public.take_on_rows n set verdict = 'known', record_id = k.record_id
    from (select distinct on (o.key) o.key, o.record_id
            from public.take_on_rows o join public.take_on_batches ob on ob.id = o.batch_id
           where o.workspace_id = p_workspace and o.verdict = 'accepted' and o.record_id is not null and o.batch_id <> b.id
             and ob.kind = b.kind and ob.state <> 'undone'
             and o.key in (select w.key from public.take_on_rows w where w.id = any (v_rows))
           order by o.key, o.applied_at desc nulls last, o.id) k
   where n.id = any (v_rows) and n.key = k.key;
  perform public.take_on_remark(p_workspace, b.kind, v_rows);
  for r in select * from public.take_on_rows where id = any (v_rows) and verdict is null order by line loop
    v_refusal := public.take_on_try(r);
    update public.take_on_rows set verdict = case when v_refusal is null then 'accepted' else 'refused' end, refusal = v_refusal
     where id = r.id;
  end loop;
  return public.take_on_answer(b.id);
end;
$function$
