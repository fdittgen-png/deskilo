-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_known(p_batch take_on_batches, p_rows uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.take_on_rows n
     set verdict = 'known', record_id = k.record_id,
         data = case when not k.gone then n.data end, remarks = case when not k.gone then n.remarks end
    from (select distinct on (o.key) o.key, o.record_id,
                 p_batch.kind = 'customers' and not exists (select 1 from public.members m
                                                             where m.id = o.record_id and m.status <> 'exited') gone
            from public.take_on_rows o join public.take_on_batches ob on ob.id = o.batch_id
           where o.workspace_id = p_batch.workspace_id and o.verdict = 'accepted' and o.record_id is not null
             and o.batch_id <> p_batch.id and ob.kind = p_batch.kind and ob.state <> 'undone'
             and o.key in (select w.key from public.take_on_rows w where w.id = any (p_rows))
           order by o.key, o.applied_at desc nulls last, o.id) k
   where n.id = any (p_rows) and n.key = k.key;
$function$
