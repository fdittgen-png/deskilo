-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_visibility(p_field text, p_audience text, p_workspaces uuid[] DEFAULT NULL::uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if p_field is null or p_field not in
     ('identity', 'about', 'contact_channels', 'presence', 'reachability', 'busy_times') then
    raise exception 'unknown field';
  end if;
  if p_audience is null or p_audience not in
     ('nobody', 'my_spaces', 'chosen_spaces', 'signed_in') then
    raise exception 'unknown audience';
  end if;
  if p_audience = 'chosen_spaces' then
    if coalesce(cardinality(p_workspaces), 0) = 0 then
      raise exception 'choose at least one space';
    end if;
    if cardinality(p_workspaces) > 200 or exists (
         select 1 from unnest(p_workspaces) w
          where w is null or not exists (
            select 1 from public.members m
             where m.workspace_id = w and m.user_id = auth.uid()
               and m.status in ('active', 'paused'))) then
      raise exception 'choose spaces you belong to';
    end if;
  end if;
  perform public.write_account_audience(auth.uid(), p_field, p_audience, p_workspaces);
end;
$function$
