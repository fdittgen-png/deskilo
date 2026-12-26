-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.register_nfc_badge(p_workspace_id uuid, p_member_id uuid, p_uid text, p_label text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid text;
  v_id uuid;
begin
  if not public.has_permission(p_workspace_id, 'operateKiosk') then
    raise exception 'not an admin of this workspace' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'nfcBadges');
  if not exists (select 1 from public.members
                  where id = p_member_id and workspace_id = p_workspace_id
                    and status = 'active' and not is_kiosk) then
    raise exception 'unknown member';
  end if;
  -- Normalization contract (client mirrors it): lowercase hex, no
  -- separators. 4–10 tag-UID bytes → 8–20 hex chars.
  v_uid := lower(regexp_replace(coalesce(p_uid, ''), '[^0-9a-fA-F]', '', 'g'));
  if v_uid !~ '^[0-9a-f]{8,20}$' then
    raise exception 'invalid tag uid';
  end if;
  begin
    insert into public.member_badges
      (workspace_id, member_id, token_hash, label, kind)
    values (p_workspace_id, p_member_id, public.badge_token_hash(v_uid),
            coalesce(p_label, ''), 'nfc')
    returning id into v_id;
  exception when unique_violation then
    -- the client pins this substring
    raise exception 'tag already registered';
  end;
  return v_id;
end;
$function$
