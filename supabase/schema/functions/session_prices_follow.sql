-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_prices_follow(p_workspace_id uuid, p_service_id uuid, p_entry_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_price bigint;
  v_currency text;
  v_ids uuid[];
  v_count int;
begin
  -- the service's lock before the sessions': two changes of one price, or a change and the timetable, follow each other
  select nullif(s.price_cents, 0), case when s.price_cents > 0 then w.currency_code end into v_price, v_currency
    from public.services s join public.workspaces w on w.id = s.workspace_id
   where s.workspace_id = p_workspace_id and s.id = p_service_id and s.offered_as = 'class'
     for share of s;
  if not found then
    return 0;
  end if;
  -- Each session is locked first, as a booking locks it, and asked for its bookings again in the statement after: a
  -- booking that was under way is seen there and keeps the price it was made at; one that comes later waits and reads
  -- the new price.
  select array_agg(l.id) into v_ids
    from (select s.id from public.sessions s
           where s.workspace_id = p_workspace_id and s.service_id = p_service_id and s.state = 'scheduled'
             and s.starts_at > public.business_now(p_workspace_id) and s.course_series_id is null
             and (p_entry_id is null or s.entry_id = p_entry_id)
             and (s.offered_price_minor, s.currency) is distinct from (v_price, v_currency)
             and not exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled')
           order by s.id
             for update) l;
  -- the session's revision stays: it counts the changes people are told of, and nobody booked these
  update public.sessions s
     set offered_price_minor = v_price, currency = v_currency
   where s.id = any (v_ids)
     and not exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
  get diagnostics v_count = row_count;
  return v_count;
end;
$function$
