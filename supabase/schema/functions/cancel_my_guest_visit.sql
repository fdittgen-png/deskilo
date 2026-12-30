-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_my_guest_visit(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.guest_participations;
begin
  perform public.mcp_require_native();
  select * into v from public.guest_participations
   where id = p_id and guest_user_id = auth.uid() for update;
  if v.id is null then raise exception 'unknown visit' using errcode = '42501'; end if;
  if v.status not in ('requested', 'confirmed') or v.ends_at <= public.business_now(v.workspace_id) then
    return jsonb_build_object('status', 'unchanged', 'current',
      (public.guest_participation_self_view(v))->>'status', 'revision', v.revision);
  end if;
  update public.guest_participations
     set status = 'cancelled', cancelled_at = public.business_now(v.workspace_id), revision = revision + 1
   where id = v.id
  returning * into v;
  insert into public.guest_participation_audit (participation_id, action, actor_user_id)
  values (v.id, 'cancelled', auth.uid());
  return jsonb_build_object('status', 'cancelled', 'current', v.status, 'revision', v.revision);
end;
$function$
