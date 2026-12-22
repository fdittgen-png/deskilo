-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_buy_offer_v1(p_workspace uuid, p_session uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  v_member public.members := public.class_buyer_of(p_workspace, actor);
  v_guest boolean := v_member.user_id is null;
  -- a guest's own purchases stay readable after the business stops selling to guests: they may still owe or be owed
  v_who uuid := coalesce(v_member.id, public.class_guest_of(p_workspace, actor));
  v_open boolean := not v_guest
    or coalesce(public.session_rule_setting(p_workspace, 'sessions.guest_purchases') = 'true'::jsonb, false);
  v_s public.sessions;
  v_ws public.workspaces;
  v_sellable boolean;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace and s.id = p_session;
  -- the class as the directory shows it, or one the person already holds a place in
  if v_s.id is null or not (public.class_visible_v1(v_s)
                            or exists (select 1 from public.session_bookings b where b.session_id = v_s.id
                                          and b.member_id = v_who and b.state = 'held')) then
    perform public.refuse('DKN01', null, 'this class is not open to you');
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace;
  -- nothing on sale to an account that is no member unless the business sells to guests: class_buy_v1 refuses it
  v_sellable := coalesce(v_s.offered_price_minor, 0) > 0 and public.feature_effective(p_workspace, 'sessionPasses')
    and v_open
    and public.feature_effective(p_workspace, 'standaloneInvoicing') and public.feature_effective(p_workspace, 'invoiceCreditNotes');
  return jsonb_build_object(
    'seller', v_ws.name, 'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'cancel_hours', (public.session_booking_rules(p_workspace, v_s.service_id) ->> 'cancel_hours')::int,
    'hold_minutes', (public.session_rule_setting(p_workspace, 'sessions.appointment_hold_minutes') #>> '{}')::int,
    'covered', v_open and v_who is not null and public.session_entitlement_covers(p_workspace, v_who, v_s.id),
    -- who the invoice will name: a guest confirms it before buying. Their last confirmed details, else their own profile
    'guest', v_guest,
    'buyer', case when v_guest and v_sellable then public.billing_party_clean(coalesce(
       public.billing_party_buyer(p_workspace, v_who), (select to_jsonb(pr) from public.profiles pr where pr.id = actor))) end,
    'products', case when v_sellable then coalesce((
       select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'sessions', p.sessions,
                                           'validity_days', p.validity_days, 'price_minor', p.price_minor,
                                           'currency', p.currency,
                                           'withdrawal', public.class_withdrawal_terms(
                                             public.member_issuer_country(p_workspace, v_who),
                                             public.workspace_today(p_workspace), p.sessions) - 'rule_id')
                        order by p.price_minor, p.name, p.id)
         from public.session_entitlement_products p
        where p.workspace_id = p_workspace and p.currency = v_ws.currency_code
          and public.session_place_product_applies(p, v_s)), '[]'::jsonb) else '[]'::jsonb end,
    'pending', (select public.session_place_purchase_answer(pp) from public.session_place_purchases pp
                  join public.session_bookings b on b.id = pp.booking_id
                 where pp.session_id = v_s.id and pp.state = 'held' and b.member_id = v_who),
    'late', coalesce((select jsonb_agg(public.session_place_purchase_answer(pp) order by pp.lapsed_at desc, pp.id)
                        from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
                       where pp.session_id = v_s.id and pp.reconcile_state is not null and b.member_id = v_who), '[]'::jsonb));
end;
$function$
