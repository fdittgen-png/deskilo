-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_organisation_houses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'only a person reads the houses they may join' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'organisation_id', o.id, 'organisation_name', o.name,
             'workspace_id', w.id, 'name', w.name,
             'country_code', w.country_code, 'currency_code', w.currency_code,
             'request', case when m.status = 'pending' then 'pending' end,
             'welcome', w.id = any (o.welcoming_houses))
           order by o.name, w.id = o.head_workspace_id desc, lower(w.name), w.id)
      from public.organisations o
      join public.workspaces w on w.organisation_id = o.id
       and not (w.pair_id is not null and w.environment <> 'prod')
      left join public.members m on m.workspace_id = w.id and m.user_id = auth.uid()
     where coalesce(m.status, 'exited') not in ('active', 'paused')
       and exists (select 1 from public.workspaces x
                     join public.members mx on mx.workspace_id = x.id
                      and mx.user_id = auth.uid() and mx.status = 'active'
                    where x.organisation_id = o.id)), '[]'::jsonb);
end;
$function$
