-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refresh_public_person_card(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_about boolean;
begin
  if p_user is null then return; end if;
  if exists (select 1 from public.account_public_profiles where user_id = p_user) then
    v_about := public.account_audience_of(p_user, 'about') = 'signed_in';
    insert into public.public_person_cards (user_id, name, profession, bio)
    select p_user, coalesce(p.display_name, ''),
           case when v_about then coalesce(a.profession, '') else '' end,
           case when v_about then coalesce(a.bio, '') else '' end
      from public.profiles p
      left join public.account_about a on a.user_id = p.id
     where p.id = p_user
    on conflict (user_id) do update
      set name = excluded.name, profession = excluded.profession, bio = excluded.bio;
  else
    delete from public.public_person_cards where user_id = p_user;
  end if;
end;
$function$
