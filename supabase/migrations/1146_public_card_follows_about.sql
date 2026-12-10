-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a published card loses its profession and bio while the person's About audience is narrower than every signed-in
-- person; nothing the person wrote is deleted, and widening About shows them again)
--
-- #4809 (the owner's decision of 10 December 2026) -- the public profile card follows the About audience. A card is
-- read by anyone, signed in or not, so it carries the profession and the bio only when the person lets the widest
-- audience About knows (every signed-in person) read them; otherwise it carries the name alone. The card follows the
-- audience as it follows the text: changing who reads About refreshes it.

-- restates 0390: the profession and the bio only for an About read by every signed-in person
create or replace function public.refresh_public_person_card(p_user uuid)
returns void language plpgsql security definer set search_path = public as $fn$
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
$fn$;
revoke execute on function public.refresh_public_person_card(uuid) from public, anon, authenticated;

-- Who reads About decides the card too.
drop trigger if exists public_person_card_on_audience on public.account_field_audience;
create trigger public_person_card_on_audience
  after insert or update or delete on public.account_field_audience
  for each row execute function public.public_person_card_sync();

-- Every card published before this follows its About audience now.
select public.refresh_public_person_card(user_id) from public.account_public_profiles;

select public.set_deskilo_schema_version(1146);
