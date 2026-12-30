-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_roles_released()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_teachers jsonb;
  v_suppliers int := 0;
  v_person uuid := public.directory_person_canonical(new.person_id);
  v_erasure boolean := coalesce(current_setting('deskilo.member_erasure', true), '') = 'on';
begin
  select coalesce(jsonb_agg(jsonb_build_object('practitioner', p.id, 'name', p.display_name,
           'future', (select count(*) from public.sessions s join public.session_leaders l on l.session_id = s.id where l.practitioner_id = p.id
                        and s.state = 'scheduled' and s.starts_at > public.business_now(new.workspace_id)))), '[]'::jsonb)
    into v_teachers
    from public.session_practitioners p
   where p.workspace_id = new.workspace_id and p.member_id = new.id and p.retired_at is null;
  perform set_config('deskilo.role_link', 'on', true);
  -- the consent to the public page was the member's: it goes with them
  update public.session_practitioners set member_id = null, public_consent = false
   where workspace_id = new.workspace_id and member_id = new.id;
  perform set_config('deskilo.role_link', '', true);
  if v_person is not null then
    -- a count only: the supplier records are for those who manage purchases, the notice for those who manage members
    select count(*)::int into v_suppliers
      from public.suppliers s where s.workspace_id = new.workspace_id
       and public.directory_person_canonical(s.person_id) = v_person;
    if v_erasure and not exists (select 1 from public.members m
                                  where m.workspace_id = new.workspace_id and m.id <> new.id and m.status <> 'exited'
                                    and public.directory_person_canonical(m.person_id) = v_person) then
      perform set_config('deskilo.party_link', 'on', true);
      update public.suppliers s set person_id = null
       where s.workspace_id = new.workspace_id and public.directory_person_canonical(s.person_id) = v_person;
      perform set_config('deskilo.party_link', '', true);
    end if;
  end if;
  if jsonb_array_length(v_teachers) > 0 or v_suppliers > 0 then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (new.workspace_id, 'member_roles_left', 'created', new.id, new.id,
            jsonb_build_object('teachers', v_teachers, 'suppliers', v_suppliers, 'erased', v_erasure), 'applied');
  end if;
  return new;
end;
$function$
