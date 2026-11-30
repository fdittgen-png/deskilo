-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_my_badge(p_badge_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_count int;
begin
  update public.member_badges b
    set revoked_at = now()
    where b.id = p_badge_id and b.revoked_at is null
      and exists (select 1 from public.members m
                   where m.id = b.member_id and m.user_id = auth.uid());
  get diagnostics v_count = row_count;
  if v_count = 0 then raise exception 'unknown badge'; end if;
end;
$function$
