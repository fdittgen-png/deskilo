-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_departures;
begin
  if auth.uid() is not null and public.business_moved_gone(p_workspace_id) is not null then
    return public.business_moved_gone(p_workspace_id);
  end if;
  if auth.uid() is null or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                                        and m.status <> 'exited') then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  if public.business_moved_away(p_workspace_id) then
    select d.* into v from public.business_departures d
     where d.ended_at is null and d.released_at is not null
       and d.business_id in (select w.id from public.workspaces w
                              where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  end if;
  if v.id is null then return '{"moved": false}'; end if;
  return jsonb_build_object('moved', true, 'name', v.to_label, 'address', v.to_address, 'country', v.to_country, 'key', v.to_key,
                            'server', v.to_server, 'moved_at', v.released_at)
    || coalesce((select jsonb_build_object('records_asked_at', r.asks_at, 'records_go_at', r.goes_at) from public.business_old_records r
                  where r.departure_id = v.id and (r.agreed_at is not null or r.asks_at <= now() + public.business_old_records_notice())), '{}');
end
$function$
