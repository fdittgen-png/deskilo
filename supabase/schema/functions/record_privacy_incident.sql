-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_privacy_incident(p_workspace_id uuid, p_kind text, p_note text DEFAULT ''::text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_note text := coalesce(btrim(p_note), '');
  v_told integer;
  v_done jsonb;
begin
  v_me := public.my_active_member(p_workspace_id);
  -- The right itself decides: an owner holds every permission, and a co-owner
  -- holds it only when the workspace's co-owner list does (an explicit list
  -- without managePrivacy is respected here as everywhere).
  if not public.has_permission(p_workspace_id, 'managePrivacy') then
    raise exception 'not allowed to record a privacy incident' using errcode = '42501';
  end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'record_privacy_incident',
      md5(jsonb_build_array(auth.uid(), p_kind, v_note)::text));
    if v_done is not null then return (v_done ->> 'told')::integer; end if;
  end if;
  if p_kind is null or p_kind not in ('data_breach', 'wrong_invoice', 'other') then
    raise exception 'unknown incident kind' using errcode = '22023';
  end if;
  if length(v_note) > 1000 then
    raise exception 'the note is limited to 1000 characters' using errcode = '22023';
  end if;
  with told as (
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    select p_workspace_id, 'privacy_incident', 'created', v_me.id, h.id,
           jsonb_build_object('kind', p_kind, 'note', v_note), 'applied'
      from public.members h
     where h.workspace_id = p_workspace_id and h.status = 'active'
       and public.member_has_permission(h.id, 'managePrivacy')
    returning 1)
  select count(*) into v_told from told;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('told', v_told));
  end if;
  return v_told;
end $function$
