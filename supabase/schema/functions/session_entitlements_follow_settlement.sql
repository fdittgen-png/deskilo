-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_follow_settlement(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date;
begin
  if p_invoice_id is null
     or not exists (select 1 from public.session_entitlements e where e.source_invoice_id = p_invoice_id)
     or not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  if exists (select 1 from public.invoice_matches m join public.invoices i on i.id = m.invoice_id
              where m.invoice_id = p_invoice_id and m.status = 'confirmed'
                and (m.paid_cents >= i.total_cents or m.resolution = 'under_accepted')) then
    v_today := public.workspace_today(p_workspace_id);
    update public.session_entitlements e
       set state = 'active', valid_from = v_today,
           valid_until = v_today + (e.product ->> 'validity_days')::int - 1, revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'pending';
  else
    update public.session_entitlements e
       set state = 'pending', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'active' and e.credit_by_member_id is null
       and not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used');
  end if;
end;
$function$
