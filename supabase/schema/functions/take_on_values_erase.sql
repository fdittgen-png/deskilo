-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_values_erase(p_workspace_id uuid, p_member uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.take_on_rows r
     set data = null, remarks = null,
         verdict = case when r.record_id is null and r.refusal is null then 'known' else r.verdict end,
         record_id = case when r.refusal is null then coalesce(r.record_id, p_member) end,
         refusal = (select jsonb_object_agg(e.key, e.value) from jsonb_each(r.refusal) e where e.key in ('code', 'field', 'reason', 'line'))
    from public.take_on_batches b
   where b.id = r.batch_id and r.workspace_id = p_workspace_id
     and (p_member in (r.record_id, r.former_id)
          or (b.kind = 'customers' and r.key in (select o.key from public.take_on_rows o
                                                  where o.workspace_id = p_workspace_id and o.key <> ''
                                                    and p_member in (o.record_id, o.former_id))));
$function$
