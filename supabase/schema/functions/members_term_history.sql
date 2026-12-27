-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_term_history()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := public.workspace_today(new.workspace_id);
  v_month date := date_trunc('month', v_today)::date;
begin
  if new.status = 'exited' and old.status is distinct from 'exited' then
    -- what is due by today is in force already and stays so for the months until now
    update public.member_term_changes
       set state = 'applied', applied_on = v_today,
           from_pct = case when kind = 'share' then coalesce(old.subscription_pct, 100) end,
           from_status = case when kind = 'status' then old.status end
     where member_id = new.id and state = 'scheduled' and due_on <= v_today;
    update public.member_term_changes
       set state = 'cancelled', reason = 'the member left'
     where member_id = new.id and state in ('pending', 'scheduled');
  end if;
  -- the job and an erasure record (or leave out) the change themselves
  if coalesce(current_setting('deskilo.term_change_applying', true), '') = 'on' then
    return new;
  end if;
  if new.subscription_pct is distinct from old.subscription_pct then
    insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, from_pct,
      due_on, applied_on, state, source)
    values (new.workspace_id, new.id, 'share', coalesce(new.subscription_pct, 100),
      coalesce(old.subscription_pct, 100), public.member_first_open_period(new.id, v_today),
      v_today, 'applied', 'immediate');
  end if;
  if new.status is distinct from old.status then
    insert into public.member_term_changes (workspace_id, member_id, kind, to_status, from_status,
      due_on, applied_on, state, source)
    values (new.workspace_id, new.id, 'status', new.status, old.status, v_today, v_today,
      'applied', 'immediate');
  end if;
  return new;
end;
$function$
