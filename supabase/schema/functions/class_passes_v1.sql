-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_passes_v1(p_workspace uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'purchase_id', pp.id, 'workspace', pp.workspace_id, 'seller', w.name, 'pass', e.product ->> 'name',
             'number', i.number, 'price_minor', pp.amount_minor, 'currency', pp.currency,
             'terms', t.terms - 'rule_id' - 'market',
             'can_send', n.id is null and (t.terms ->> 'state' = 'none' or (t.terms ->> 'state' = 'open'
                                           and (t.terms ->> 'until')::date >= public.workspace_today(pp.workspace_id))),
             'upcoming', (select count(*) from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id
                            join public.sessions s on s.id = b.session_id
                           where u.entitlement_id = e.id and u.state = 'used' and b.state = 'booked' and s.starts_at > public.business_now(s.workspace_id)),
             'notice', case when n.id is not null then public.session_withdrawal_answer(n) end)
             order by pp.created_datetime desc, pp.id)
      from public.session_place_purchases pp
      join public.session_bookings bk on bk.id = pp.booking_id
      join public.session_entitlements e on e.id = pp.entitlement_id
      join public.invoices i on i.id = pp.invoice_id
      join public.workspaces w on w.id = pp.workspace_id
      left join public.session_withdrawal_notices n on n.purchase_id = pp.id
      cross join lateral (select public.class_purchase_terms(pp) as terms) t
     -- the caller's own records first, so no other purchase is ever looked at
     where bk.member_id in (select m.id from public.members m where m.user_id = actor
                            union all select r.id from public.class_guest_records(actor) r(id))
       and (p_workspace is null or pp.workspace_id = p_workspace)
       and (n.id is not null or (pp.state = 'paid' and e.state <> 'revoked'
                                 and (e.valid_until is null or e.valid_until >= public.workspace_today(pp.workspace_id))))
  ), '[]'::jsonb);
end;
$function$
