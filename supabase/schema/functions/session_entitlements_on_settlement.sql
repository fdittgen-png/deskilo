-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_settlement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date;
begin
  if not exists (select 1 from public.session_entitlements e where e.source_invoice_id = new.invoice_id and e.state = 'pending') then
    return new;
  end if;
  if not public.feature_effective(new.workspace_id, 'sessionPasses') then
    return new;
  end if;
  if (select coalesce(sum(m.amount_cents), 0) from public.invoice_match_payments m where m.invoice_id = new.invoice_id)
     < (select i.total_cents from public.invoices i where i.id = new.invoice_id) then
    return new;
  end if;
  v_today := public.workspace_today(new.workspace_id);
  update public.session_entitlements e
     set state = 'active', valid_from = v_today,
         valid_until = v_today + (e.product ->> 'validity_days')::int - 1, revision = e.revision + 1
   where e.source_invoice_id = new.invoice_id and e.state = 'pending';
  return new;
end;
$function$
