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
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'charge', 'service',
      (p_event.payload->>'amount_cents')::int,
      (p_event.payload->>'name') || ' x' || (p_event.payload->>'quantity'),
      coalesce(p_event.payload->>'period', v_month),
      p_event.id,
      (p_event.payload->>'vat_percent')::numeric
    );
  end if;
end;
$function$
