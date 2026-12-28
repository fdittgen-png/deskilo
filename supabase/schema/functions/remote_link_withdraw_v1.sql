-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_withdraw_v1(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  i public.remote_link_invitations;
begin
  select * into i from public.remote_link_invitations where link_id = p_link_id order by generation desc limit 1 for update;
  if i.id is null or not public.is_member_of(i.workspace_id) then
    raise exception 'unknown invitation' using errcode = 'DKU04';
  end if;
  perform public.remote_link_actor(i.workspace_id, i.side, false, false);
  if i.used_at is not null then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  update public.remote_link_invitations set revoked_at = coalesce(revoked_at, now()), ticket_secret_id = null where id = i.id;
  return jsonb_build_object('link_id', p_link_id, 'replayed', i.revoked_at is not null);
end;
$function$
