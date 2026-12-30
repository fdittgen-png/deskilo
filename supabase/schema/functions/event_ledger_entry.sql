-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_ledger_entry(p_event events)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the business's month, for a request that names none
  v_month text := to_char(public.workspace_today(p_event.workspace_id), 'YYYY-MM');
  v_wanted text;
  v_bill text;
  v_day date;
  v_what text;
begin
  if p_event.type in ('payment','expense') then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, occurred_on)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'credit',
      case when p_event.type = 'payment' then 'payment' else 'expense' end,
      (p_event.payload->>'amount_cents')::int,
      coalesce(p_event.payload->>'note', ''),
      coalesce(p_event.payload->>'period', v_month),
      p_event.id,
      (p_event.payload->>'paid_on')::date
    );
  elsif p_event.type = 'service_charge' then
    -- the lock a bill is made under: a bill being made is waited for and then seen, so the charge stands on it or on the next
    perform pg_advisory_xact_lock(hashtext(p_event.workspace_id::text));
    v_wanted := coalesce(p_event.payload->>'wanted_period', p_event.payload->>'period', v_month);
    v_bill := public.member_open_charge_period(p_event.subject_member_id, coalesce(p_event.payload->>'period', v_month));
    v_day := coalesce((p_event.payload->>'day')::date, public.book_local_day(p_event.workspace_id, p_event.created_at));
    v_what := (p_event.payload->>'name') || ' x' || (p_event.payload->>'quantity');
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent, occurred_on, text_facts)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'charge', 'service',
      (p_event.payload->>'amount_cents')::int,
      v_what,
      v_bill,
      p_event.id,
      (p_event.payload->>'vat_percent')::numeric,
      -- on the bill of another month the line says its day; on its own month it reads as it always did
      case when v_bill <> v_wanted then v_day end,
      case when v_bill <> v_wanted then public.charge_day_facts(v_what, v_day) end
    );
    -- the request says the month that bills it: the bill of a month is read from there too
    if v_bill is distinct from p_event.payload->>'period' then
      update public.events
         set payload = payload || jsonb_build_object('period', v_bill, 'wanted_period', v_wanted, 'day', v_day)
       where id = p_event.id;
    end if;
  end if;
end;
$function$
