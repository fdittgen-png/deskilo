-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_organisations_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', o.id, 'name', o.name, 'head_workspace_id', o.head_workspace_id,
             'houses', (
               select jsonb_agg(jsonb_build_object(
                        'workspace_id', w.id, 'name', w.name, 'country_code', w.country_code,
                        'currency_code', w.currency_code,
                        'role', case when m.is_owner then 'owner'
                                     when m.co_owner = 'active' then 'co_owner'
                                     when m.is_admin then 'admin' else 'member' end)
                      order by w.id = o.head_workspace_id desc, w.name)
                 from public.workspaces w
                 join public.members m on m.workspace_id = w.id
                  and m.user_id = auth.uid() and m.status = 'active'
                where w.organisation_id = o.id))
           order by o.name)
      from public.organisations o
     where exists (select 1 from public.workspaces w
                     join public.members m on m.workspace_id = w.id
                      and m.user_id = auth.uid() and m.status = 'active'
                    where w.organisation_id = o.id)), '[]'::jsonb);
end;
$function$
