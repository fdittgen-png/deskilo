-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accept_privacy_policy(p_version text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_notice public.privacy_notices;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_notice from public.privacy_notices
   where space_id is null and status = 'published';
  if v_notice.id is null or v_notice.version is distinct from btrim(p_version) then
    raise exception 'that is not the current privacy notice of this installation';
  end if;
  insert into public.privacy_notice_acknowledgments (user_id, notice_id)
  values (auth.uid(), v_notice.id)
  on conflict (user_id, notice_id) do nothing;
  update public.profiles
     set privacy_accepted_version = v_notice.version,
         privacy_accepted_at = now()
   where id = auth.uid();
  if not found then
    insert into public.profiles (id, privacy_accepted_version, privacy_accepted_at)
    values (auth.uid(), v_notice.version, now());
  end if;
end $function$
