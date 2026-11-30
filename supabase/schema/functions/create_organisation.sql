-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_organisation(p_head uuid, p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  perform public.organisation_owner_check(p_head);
  perform public.organisation_feature_check(p_head);
  perform public.organisation_head_check(p_head);
  if length(btrim(coalesce(p_name, ''))) not between 1 and 200 then
    raise exception 'an organisation needs a name' using errcode = '22023';
  end if;
  if (select organisation_id from public.workspaces where id = p_head) is not null then
    raise exception 'this business is already in an organisation' using errcode = '22023';
  end if;
  insert into public.organisations (name, head_workspace_id) values (btrim(p_name), p_head)
  returning id into v_id;
  perform public.organisation_place(p_head, v_id);
  return v_id;
end;
$function$
