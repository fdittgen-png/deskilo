-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_guest_visit(p_workspace_id uuid, p_site_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_client_request_id uuid, p_message text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.guest_participations;
begin
  perform public.mcp_require_native();
  if p_client_request_id is null then raise exception 'a visit request needs its id'; end if;
  if p_starts_at is null or p_ends_at is null or p_ends_at <= p_starts_at then
    raise exception 'a visit needs a start and a later end';
  end if;
  if p_ends_at <= public.business_now(p_workspace_id) then raise exception 'a visit in the past cannot be asked for'; end if;
  if length(coalesce(p_message, '')) > 1000 then raise exception 'the message is too long'; end if;
  if not exists (select 1 from public.workspaces w where w.id = p_workspace_id)
     or not public.feature_effective(p_workspace_id, 'guestParticipation') then
    raise exception 'this space does not admit guests' using errcode = '42501';
  end if;
  if p_site_id is not null and not exists (
       select 1 from public.sites s where s.id = p_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the site is not this space''s' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    p_workspace_id::text || '|' || auth.uid()::text || '|' || p_client_request_id::text, 1835));
  select * into v from public.guest_participations
   where workspace_id = p_workspace_id and guest_user_id = auth.uid()
     and client_request_id = p_client_request_id;
  if v.id is not null then
    if v.site_id is distinct from p_site_id or v.starts_at <> p_starts_at or v.ends_at <> p_ends_at then
      raise exception 'this request id was used for another visit' using errcode = '23505';
    end if;
    return jsonb_build_object('status', 'replayed', 'visit', public.guest_participation_self_view(v));
  end if;
  insert into public.guest_participations
    (workspace_id, site_id, guest_user_id, client_request_id, starts_at, ends_at, message)
  values (p_workspace_id, p_site_id, auth.uid(), p_client_request_id, p_starts_at, p_ends_at,
          btrim(coalesce(p_message, '')))
  returning * into v;
  insert into public.guest_participation_audit (participation_id, action, actor_user_id, detail)
  values (v.id, 'requested', auth.uid(), jsonb_build_object('client_request_id', p_client_request_id));
  return jsonb_build_object('status', 'created', 'visit', public.guest_participation_self_view(v));
end;
$function$
