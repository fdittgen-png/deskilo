-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.register_my_nfc_badge(p_workspace_id uuid, p_uid text, p_label text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_uid text;
  v_id uuid;
begin
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid()
      and status = 'active' and not is_kiosk;
  if v_member.id is null then raise exception 'not an active member'; end if;
  perform public.require_feature(p_workspace_id, 'nfcBadges');
  -- Normalization contract (0046): lowercase hex, no separators.
  v_uid := lower(regexp_replace(coalesce(p_uid, ''), '[^0-9a-fA-F]', '', 'g'));
  if v_uid !~ '^[0-9a-f]{8,20}$' then
    raise exception 'invalid tag uid';
  end if;
  begin
    insert into public.member_badges
      (workspace_id, member_id, token_hash, label, kind)
    values (p_workspace_id, v_member.id, public.badge_token_hash(v_uid),
            coalesce(p_label, ''), 'nfc')
    returning id into v_id;
  exception when unique_violation then
    -- the client pins this substring
    raise exception 'tag already registered';
  end;
  return v_id;
end;
$function$
