-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decide_guest_visit(p_id uuid, p_accept boolean, p_host_note text DEFAULT ''::text, p_expected_revision integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.guest_participations;
begin
  perform public.mcp_require_native();
  select * into v from public.guest_participations where id = p_id for update;
  if v.id is null then raise exception 'unknown visit' using errcode = '42501'; end if;
  if not public.has_permission(v.workspace_id, 'manageReservations')
     or not public.feature_effective(v.workspace_id, 'guestParticipation') then
    raise exception 'only someone who manages this space''s reservations admits guests'
      using errcode = '42501';
  end if;
  if length(coalesce(p_host_note, '')) > 1000 then raise exception 'the note is too long'; end if;
  if p_expected_revision is not null and p_expected_revision <> v.revision then
    return jsonb_build_object('status', 'conflict', 'current', v.status, 'revision', v.revision);
  end if;
  if v.status <> 'requested' then
    return jsonb_build_object('status', 'unchanged', 'current', v.status, 'revision', v.revision);
  end if;
  update public.guest_participations
     set status = case when p_accept then 'confirmed' else 'declined' end,
         decided_at = public.business_now(v.workspace_id), decided_by = auth.uid(),
         host_note = btrim(coalesce(p_host_note, '')), revision = revision + 1
   where id = v.id
  returning * into v;
  insert into public.guest_participation_audit (participation_id, action, actor_user_id)
  values (v.id, v.status, auth.uid());
  return jsonb_build_object('status', 'decided', 'current', v.status, 'revision', v.revision);
end;
$function$
