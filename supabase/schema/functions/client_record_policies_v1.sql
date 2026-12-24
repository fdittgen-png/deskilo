-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_policies_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- either right opens the page; the door asks for the one the person has, and refuses who has neither
  perform public.command_actor(p_workspace_id,
                               case when public.has_permission(p_workspace_id, 'administerClientRecords')
                                    then 'administerClientRecords' else 'writeClientRecords' end, 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  return jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'category', p.category, 'period_months', p.period_months,
                                        'action', p.end_action) order by lower(p.name), p.id)
      from public.retention_policies p
     where p.workspace_id = p_workspace_id and p.retired_at is null and p.period_months is not null
       and (p.effective_from is null or p.effective_from <= public.workspace_today(p_workspace_id))), '[]'::jsonb));
end;
$function$
