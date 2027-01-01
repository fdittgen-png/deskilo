-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_dsfinvk_filed_under(p_workspace_id uuid, p_session_id uuid, p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('site_id', coalesce(max(t.site_id::text), ''), 'day_close', coalesce(max(d.number), ''))
    from public.counter_till_sessions s
    join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
    left join public.counter_day_closes d on d.workspace_id = s.workspace_id and d.id = s.day_close_id
   where s.workspace_id = p_workspace_id
     and s.id = coalesce(p_session_id,
           (select coalesce(r.till_session_id, o.till_session_id) from public.counter_receipts r
              left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
             where r.workspace_id = p_workspace_id and r.id = p_receipt_id))
$function$
