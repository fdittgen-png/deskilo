-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_term_changes_rebalance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at timestamptz;
begin
  if tg_op = 'UPDATE' and new.state is not distinct from old.state and new.due_on = old.due_on then
    return null;
  end if;
  for v_at in
    select min(r.starts_at)
      from public.member_credit_uses u
      join public.reservations r on r.id = u.reservation_id
     where r.member_id = new.member_id and u.released_at is null
     group by date_trunc('month', r.starts_at)
  loop
    perform public.rebalance_member_credits(new.member_id, v_at, null);
  end loop;
  return null;
end;
$function$
