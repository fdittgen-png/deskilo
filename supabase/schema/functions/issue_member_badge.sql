-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.issue_member_badge(p_workspace_id uuid, p_member_id uuid, p_label text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_token text;
  v_id uuid;
begin
  if not public.has_permission(p_workspace_id, 'operateKiosk') then
    raise exception 'not an admin of this workspace' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'qrBadges');
  if not exists (select 1 from public.members
                  where id = p_member_id and workspace_id = p_workspace_id
                    and status = 'active' and not is_kiosk) then
    raise exception 'unknown member';
  end if;
  -- 32 random bytes, hex — shown once as the badge QR payload.
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.member_badges (workspace_id, member_id, token_hash, label)
  values (p_workspace_id, p_member_id, public.badge_token_hash(v_token),
          coalesce(p_label, ''))
  returning id into v_id;
  return jsonb_build_object('badge_id', v_id, 'token', v_token);
end;
$function$
