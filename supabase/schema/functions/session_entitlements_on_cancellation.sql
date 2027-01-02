-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_cancellation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice uuid := coalesce(new.credit_of_invoice_id, new.id);
begin
  if public.invoice_cancelled_whole(v_invoice) then
    perform public.session_entitlements_follow_settlement(new.workspace_id, v_invoice);
  elsif tg_op = 'UPDATE' and new.credit_of_invoice_id is not null
        -- with this credit note the invoice was cancelled as a whole, so it is what ended the pass
        and exists (select 1 from public.invoices i where i.id = v_invoice and i.total_cents <= -new.total_cents
                     - (select coalesce(sum(c.total_cents), 0) from public.invoices c
                         where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null)) then
    -- sold on credit or used already it is valid again, as such a pass never waits for its money; any other waits, and
    -- becomes valid below where the invoice is paid
    update public.session_entitlements e
       set state = case when e.credit_by_member_id is not null or public.session_month_renewed(e.id) or exists (
                          select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used')
                        then 'active' else 'pending' end,
           revision = e.revision + 1
     where e.source_invoice_id = v_invoice and e.source_kind = 'sale' and e.state = 'revoked'
       and not exists (select 1 from public.session_withdrawal_notices n where n.entitlement_id = e.id)
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state = 'lapsed');
    perform public.session_entitlements_follow_settlement(new.workspace_id, v_invoice);
  end if;
  return null;
end
$function$
