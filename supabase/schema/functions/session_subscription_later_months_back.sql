-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_later_months_back(p_subscription uuid, p_period text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  v_actor public.members;
begin
  for r in select p.id, p.workspace_id, p.invoice_id, p.entitlement_id
             from public.session_subscription_periods p
             join public.session_entitlements e on e.id = p.entitlement_id
            where p.subscription_id = p_subscription and e.state <> 'revoked'
              and p.period > p_period
            order by p.period
  loop
    -- a booking takes its month under the same lock: who comes second sees what the first one did
    perform 1 from public.session_entitlements e where e.id = r.entitlement_id for update;
    continue when exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = r.entitlement_id and u.state = 'used');
    update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
     where e.id = r.entitlement_id and e.state <> 'revoked';
    if not exists (select 1 from public.invoices c where c.credit_of_invoice_id = r.invoice_id and c.voided_at is null) then
      select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = r.invoice_id;
      perform public.invoice_credit_note_whole_core(r.workspace_id, r.invoice_id, v_actor,
                                                    md5('session_subscription_withdrawn:' || r.id::text)::uuid);
    end if;
  end loop;
end;
$function$
