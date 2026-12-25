-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_on_use()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left int;
  a record;
begin
  -- the pass's lock, held by the command already: two uses never share a rest
  select e.sessions_left into v_left from public.session_entitlements e where e.id = new.entitlement_id for update;
  if tg_op = 'INSERT' then
    perform public.session_sale_use(new.id, v_left + new.units, 'sale');
    return null;
  end if;
  for a in select x.entitlement_id, x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth
             from public.session_sale_allocations x where x.workspace_id = new.workspace_id and x.use_id = new.id
            group by x.entitlement_id, x.invoice_id, x.currency loop
    begin
      perform public.session_sale_row(new.workspace_id, 'pass', a.entitlement_id, a.invoice_id, new.id, new.booking_id, 'given_back',
                                      -greatest(a.worth, 0), a.currency, a.basis);
    exception when raise_exception or integrity_constraint_violation or data_exception then
      -- the use is given back all the same; its row stands open, and the figure says so
      perform public.session_sale_row(new.workspace_id, 'pass', a.entitlement_id, a.invoice_id, new.id, new.booking_id, 'given_back', 0, a.currency, 'open');
    end;
  end loop;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the share of a use was not written: %', sqlerrm;
  return null;
end
$function$
