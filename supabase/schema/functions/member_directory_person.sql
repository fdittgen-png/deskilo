-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_directory_person()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_person uuid;
begin
  if tg_op = 'UPDATE' then
    if new.person_id is distinct from old.person_id
       and not (old.user_id is not null and new.user_id is null
                and exists (select 1 from public.business_move_before b where b.member_id = new.id and b.user_id = old.user_id
                                                                         and b.member ->> 'person_id' = new.person_id::text)) then
      raise exception 'person identity is server managed';
    end if;
    if old.user_id is not null and new.user_id is not null
       and old.user_id <> new.user_id then
      raise exception 'membership account cannot be reassigned';
    end if;
  end if;
  if new.user_id is not null then
    select person_id into strict v_person from public.profiles where id = new.user_id;
    if tg_op = 'UPDATE' and old.user_id is null then
      -- The caller claims their own member; a workspace owner cannot attach
      -- another account by editing its public membership row.
      if auth.uid() is distinct from new.user_id then
        raise exception 'membership must be claimed by its account';
      end if;
      update public.directory_people set merged_into = v_person
        where id = old.person_id and id <> v_person
          and not exists (select 1 from public.members other
            where other.person_id=old.person_id and other.id<>old.id);
    end if;
    new.person_id := v_person;
  elsif tg_op = 'INSERT' then
    insert into public.directory_people default values returning id into new.person_id;
  end if;
  new.preferred_locale_override := (select preferences->>'preferred_locale'
    from public.member_preference_overrides where member_id=new.id);
  return new;
end;
$function$
