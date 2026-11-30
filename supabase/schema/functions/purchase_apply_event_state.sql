-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_apply_event_state(p_event events)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state text := public.purchase_state_of_event(p_event.status);
  v_id uuid;
begin
  update public.purchase_documents d
     set state = v_state,
         approved_event_id = case when v_state = 'approved' then p_event.id end,
         recipient_snapshot = case when v_state = 'approved' then
           (select jsonb_build_object('workspace_id', w.id, 'name', w.name,
                                      'country_code', w.country_code)
              from public.workspaces w where w.id = p_event.workspace_id)
           else d.recipient_snapshot end,
         legacy_decided_at = case when d.legacy_qualification <> 'none'
                                  then p_event.decided_at else d.legacy_decided_at end
   where d.workspace_id = p_event.workspace_id
     and d.state in ('draft', 'pending')
     and d.id = (select s.purchase_id from public.purchase_sources s
                  where s.workspace_id = p_event.workspace_id
                    and s.source_kind = 'expense_event' and s.source_id = p_event.id)
  returning d.id into v_id;
  if v_id is not null and v_state = 'approved' then
    perform public.purchase_obligation_sync(v_id);
  end if;
end;
$function$
