-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_workspace_twin(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  twin_id uuid;
  v_pair uuid;
begin
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'only owners may create the twin' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'environmentPairs');
  select * into v_ws from public.workspaces where id = p_workspace_id;
  if public.workspace_twin_id(p_workspace_id) is not null then
    raise exception 'this workspace already has its twin' using errcode = 'DKN02', detail = 'twin_exists';
  end if;
  v_pair := coalesce(v_ws.pair_id, gen_random_uuid());
  update public.workspaces set pair_id = v_pair where id = p_workspace_id;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment, pair_id)
  values (v_ws.name, v_ws.country_code, v_ws.currency_code, v_ws.timezone,
          auth.uid(), case when v_ws.environment = 'dev' then 'prod' else 'dev' end, v_pair)
  returning id into twin_id;
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
  values (twin_id, auth.uid(), true, true, 'founder', 0);
  update public.members set member_number = public.next_document_number(twin_id, 'member')
    where workspace_id = twin_id and user_id = auth.uid();
  perform set_config('deskilo.choice_source', '{"source": "creation"}', true);
  perform public.import_workspace_configuration(twin_id, public.export_workspace_configuration(p_workspace_id), 'mirror');
  perform set_config('deskilo.choice_source', '', true);
  -- after the copy, so that a default site it brought along is the one that stays
  perform public.ensure_default_site(twin_id);
  return twin_id;
end;
$function$
