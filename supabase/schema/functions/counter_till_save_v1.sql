-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_save_v1(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_name text, p_site_id uuid, p_active boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_till public.counter_tills;
  v_result jsonb;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageSites') then
    raise exception 'not allowed to manage the tills' using errcode = 'DKN01';
  end if;
  if p_request_id is null or char_length(btrim(coalesce(p_name, ''))) not between 1 and 60 then
    raise exception 'a till has a name' using errcode = '22023';
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites s where s.id = p_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'not a site of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'site_unknown')::text;
  end if;
  v_digest := md5(coalesce(p_till_id::text, '') || '|' || btrim(p_name) || '|' || coalesce(p_site_id::text, '') || '|' || coalesce(p_active, true)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_till_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  begin
  if p_till_id is null then
    insert into public.counter_tills (workspace_id, site_id, name, active) values (p_workspace_id, p_site_id, btrim(p_name), coalesce(p_active, true)) returning * into v_till;
  else
    update public.counter_tills set name = btrim(p_name), site_id = p_site_id, active = coalesce(p_active, true)
     where id = p_till_id and workspace_id = p_workspace_id returning * into v_till;
    if v_till.id is null then
      raise exception 'not a till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
    end if;
    if not v_till.active and exists (select 1 from public.counter_till_sessions s where s.till_id = v_till.id and s.state = 'open') then
      raise exception 'a till with an open session is closed before it is switched off' using errcode = 'DKL12',
        detail = jsonb_build_object('reason', 'already_open', 'till_id', v_till.id)::text;
    end if;
  end if;
  exception when unique_violation then
    raise exception 'a till of this business already has this name' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'name_taken')::text;
  end;
  v_result := jsonb_build_object('till_id', v_till.id, 'name', v_till.name, 'active', v_till.active, 'site_id', v_till.site_id, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_till_save', v_digest, v_result);
end;
$function$
