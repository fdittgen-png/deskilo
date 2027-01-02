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
  -- whether or not the passes are on: a cancelled sale never leaves its pass to be used or waited for
  if public.invoice_cancelled_whole(p_invoice_id) then
    update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.source_kind = 'sale' and e.state <> 'revoked';
    return;
  end if;
  if p_invoice_id is null
     or not exists (select 1 from public.session_entitlements e where e.source_invoice_id = p_invoice_id)
     or not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  if exists (select 1 from public.invoice_paid_answer(p_invoice_id) a where a.whole or a.given_up) then
    v_today := public.workspace_today(p_workspace_id);
    -- a billed month keeps its month; a pass is valid from its activation for its days
    update public.session_entitlements e
       set state = 'active',
           valid_from = case when e.product ->> 'validity_days' is null then e.valid_from else v_today end,
           valid_until = case when e.product ->> 'validity_days' is null then e.valid_until
                              else v_today + (e.product ->> 'validity_days')::int - 1 end,
           revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'pending'
       -- a pass sold for a class place counts only once that place is paid: money after its hold ended activates nothing
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid');
  else
    update public.session_entitlements e
       set state = 'pending', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'active' and e.credit_by_member_id is null
       and not public.session_month_renewed(e.id)
       and not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used');
  end if;
end;
$function$
