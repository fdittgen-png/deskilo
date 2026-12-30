-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_last_day()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_last timestamptz;
  v_dated bigint;
begin
  if new.status = 'pending' then return new; end if;
  if tg_op = 'INSERT' then
    if new.matched_at < public.business_now(new.workspace_id) then return new; end if;
  elsif not (new.paid_cents > old.paid_cents or old.status = 'pending') then
    return new;
  end if;
  select max(p.matched_at), sum(p.amount_cents) into v_last, v_dated
    from public.invoice_match_payments p where p.invoice_id = new.invoice_id and p.booked_at is not null;
  if v_last is null then return new; end if;
  -- what was paid under the former rule keeps its day where that is the later one
  if tg_op = 'UPDATE' and old.status <> 'pending' and new.paid_cents > v_dated then v_last := greatest(v_last, old.matched_at); end if;
  new.matched_at := v_last;
  return new;
end
$function$
