-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_pause_money(p_member_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_due text[] := '{}';
  v_free text;
  v_month date := date_trunc('month', p_from)::date;
  v_stop date := (date_trunc('month', p_from) + interval '24 months')::date;
begin
  if extract(day from p_from) <> 1 then
    v_due := v_due || to_char(v_month, 'YYYY-MM');
    v_month := (v_month + interval '1 month')::date;
  end if;
  while (p_to is null or v_month < p_to) and v_month < v_stop loop
    if public.member_period_invoiced(p_member_id, v_month) then
      v_due := v_due || to_char(v_month, 'YYYY-MM');
    elsif v_free is null then
      v_free := to_char(v_month, 'YYYY-MM');
      exit when p_to is null;
    end if;
    v_month := (v_month + interval '1 month')::date;
  end loop;
  return jsonb_build_object('due', to_jsonb(v_due), 'first_free', v_free,
    -- the member's bookings in the months it frees: they stay, and are
    -- charged as use beyond a quota of 0
    'bookings_in_free_months', (
      select count(*)::int from public.reservations r
        join public.members m on m.id = r.member_id
        join public.workspaces w on w.id = m.workspace_id
        cross join lateral (select date_trunc('month', r.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as month) x
       where r.member_id = p_member_id and r.status in ('reserved', 'checked_in', 'completed')
         and x.month >= case when extract(day from p_from) = 1 then p_from
                             else (date_trunc('month', p_from) + interval '1 month')::date end
         and (p_to is null or x.month < p_to)
         and not public.member_period_invoiced(p_member_id, x.month)));
end;
$function$
