-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kiosk_identify(p_workspace_id uuid, p_badge_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kiosk public.members;
  v_badge public.member_badges;
  v_subject public.members;
  v_name text;
  v_avatar text;
begin
  select * into v_kiosk from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid()
      and status = 'active' and is_kiosk;
  if v_kiosk.id is null then raise exception 'not a kiosk of this workspace' using errcode = 'DKN01'; end if;

  select * into v_badge from public.member_badges
    where workspace_id = p_workspace_id
      and token_hash = public.badge_token_hash(p_badge_token)
      and revoked_at is null;
  if v_badge.id is null then
    -- an app of an earlier release reads these words (same as kiosk_act)
    raise exception 'badge not recognized' using errcode = 'DKK47';
  end if;
  select * into v_subject from public.members
    where id = v_badge.member_id and status = 'active';
  if v_subject.id is null then raise exception 'badge member not active' using errcode = 'DKK27'; end if;

  select display_name, avatar_path into v_name, v_avatar
    from public.profiles where id = v_subject.user_id;
  return jsonb_build_object(
    'member_id', v_subject.id,
    'display_name', coalesce(v_name, ''),
    'user_id', v_subject.user_id,
    'has_avatar', coalesce(v_avatar, '') <> ''
  );
end;
$function$
