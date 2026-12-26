-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_badge_auth_enabled(p_badge_id uuid, p_enabled boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_owned boolean;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select exists (
    select 1 from public.member_badges b
    join public.members m on m.id = b.member_id
    where b.id = p_badge_id and m.user_id = auth.uid()
      and b.revoked_at is null
  ) into v_owned;
  if not v_owned then raise exception 'not your badge'; end if;
  if p_enabled then
    perform public.require_feature((select b.workspace_id from public.member_badges b where b.id = p_badge_id), 'badgeSignIn');
  end if;
  -- Arming a badge without a PIN would be exactly the "UID is the
  -- password" design this feature exists to avoid.
  if p_enabled and not public.has_badge_pin() then
    -- the client pins this substring
    raise exception 'set a PIN before a badge can sign you in';
  end if;
  update public.member_badges
     set auth_enabled = p_enabled
   where id = p_badge_id;
end;
$function$
