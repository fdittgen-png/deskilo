-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_term_changes_decided()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_change uuid := (new.payload ->> 'change_id')::uuid;
  v_c public.member_term_changes;
  v_today date;
  v_on date;
  v_end date;
  v_id uuid;
begin
  if new.status = old.status or v_change is null
     or new.type not in ('subscription_change', 'member_status_change') then
    return new;
  end if;
  select * into v_c from public.member_term_changes where id = v_change;
  if v_c.id is null then return new; end if;
  if new.status = 'confirmed' then
    perform pg_advisory_xact_lock(hashtext(v_c.workspace_id::text));
    v_today := public.workspace_today(v_c.workspace_id);
    if v_c.kind = 'share' then
      v_on := greatest(v_c.due_on, public.member_first_open_period(v_c.member_id, v_today));
      update public.member_term_changes set state = 'scheduled', due_on = v_on, released_at = public.business_now(v_c.workspace_id)
       where id = v_change and state = 'pending';
      update public.events set payload = payload || jsonb_build_object('effective_on', v_on) where id = new.id;
    else
      v_on := greatest(v_c.due_on, v_today);
      select greatest(c.due_on, v_on + 1) into v_end from public.member_term_changes c
       where c.group_id = v_c.group_id and c.id <> v_change and c.state = 'pending';
      update public.member_term_changes
         set state = 'scheduled', released_at = public.business_now(v_c.workspace_id),
             due_on = case when id = v_change then v_on else v_end end
       where state = 'pending' and (id = v_change or (v_c.group_id is not null and group_id = v_c.group_id));
      update public.events set payload = payload
        || jsonb_build_object('effective_on', v_on, 'until', v_end)
        || public.member_pause_money(v_c.member_id, v_on, v_end)
       where id = new.id;
    end if;
    for v_id in select id from public.member_term_changes
                 where (id = v_change or (v_c.group_id is not null and group_id = v_c.group_id))
                   and state = 'scheduled' order by due_on, seq loop
      perform public.apply_member_term_change(v_id);
    end loop;
  elsif new.status = 'rejected' then
    update public.member_term_changes set state = 'refused', reason = 'not approved'
     where state = 'pending' and (id = v_change or (v_c.group_id is not null and group_id = v_c.group_id));
  end if;
  return new;
end;
$function$
