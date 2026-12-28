-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_members_counted_payments_at(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_match_payments
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query
  with known as materialized (
    select h.* from public.invoice_members_match_payments_at(p_workspace_id, p_member_ids, p_cutoff) h
  ), counted as materialized (
    select p.* from public.invoice_match_payments p
     where p.workspace_id = p_workspace_id and p.booked_at is not null and p.matched_at < p_cutoff
       -- what the history holds is read from it, so the period check still sees a part that was changed behind it
       and not exists (select 1 from known k where k.id = p.id and k.booked_at is not null)
       and (p.invoice_id = any (array(select i.id from public.invoices i where i.workspace_id = p_workspace_id and i.member_id = any (p_member_ids)))
            or p.payment_ledger_id = any (array(select le.id from public.ledger_entries le
                                                 where le.workspace_id = p_workspace_id and le.member_id = any (p_member_ids) and le.kind = 'credit')))
  )
  select c.* from counted c
  union all
  select k.* from known k where not exists (select 1 from counted c where c.id = k.id);
end
$function$
