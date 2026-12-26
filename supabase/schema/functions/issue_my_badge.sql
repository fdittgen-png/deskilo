-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.issue_my_badge(p_workspace_id uuid, p_label text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_token text;
  v_id uuid;
begin
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid()
      and status = 'active' and not is_kiosk;
  if v_member.id is null then raise exception 'not an active member'; end if;
  perform public.require_feature(p_workspace_id, 'qrBadges');
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.member_badges (workspace_id, member_id, token_hash, label)
  values (p_workspace_id, v_member.id, public.badge_token_hash(v_token),
          coalesce(p_label, ''))
  returning id into v_id;
  return jsonb_build_object('badge_id', v_id, 'token', v_token);
end;
$function$
