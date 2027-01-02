-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_buy_v1(p_workspace uuid, p_request_id uuid, p_session uuid, p_product uuid, p_buyer jsonb DEFAULT NULL::jsonb, p_monthly boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  v_who public.members;
  v_done jsonb;
  v_s public.sessions;
  v_p public.session_entitlement_products;
  v_b public.session_bookings;
  v_pp public.session_place_purchases;
  v_sale jsonb;
  v_hold timestamptz;
  v_max int;
  v_wait int;
  v_guest boolean;
  v_buyer jsonb;
  v_missing text[];
begin
  if p_request_id is null or p_session is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a purchase names its request and its class');
  end if;
  v_who := public.class_buyer_of(p_workspace, actor);
  v_guest := v_who.user_id is null;
  -- a guest's calls one after the other, under the lock class_reserve_v1 takes, and who they are read again under it:
  -- two calls at once find or make one guest record
  if v_guest then
    perform pg_advisory_xact_lock(hashtextextended('class:'||p_workspace::text||actor::text,0));
    v_who := public.class_buyer_of(p_workspace, actor);
    v_guest := v_who.user_id is null;
  end if;
  -- an account that is no member buys only where the business sells to guests; refused before anything is written
  if v_guest and not coalesce(public.session_rule_setting(p_workspace, 'sessions.guest_purchases') = 'true'::jsonb, false) then
    perform public.refuse('DKO08', '{"reason": "guest_purchase_off"}'::jsonb, 'this business sells passes to its members only');
  end if;
  -- a guest acts for themselves alone: v_who is the record keyed to their own account, never one they name
  if not v_guest and not public.session_may_act_for(p_workspace, v_who.id) then
    perform public.refuse('DKN01', null, 'not allowed to book for this person');
  end if;
  -- the details a guest confirmed belong to the request; a member's purchase reads their own profile and ignores them
  v_buyer := case when v_guest then public.billing_party_clean(p_buyer) end;
  v_done := public.session_request_begin(p_workspace, p_request_id, 'book',
    md5(concat_ws('|', 'class_buy', actor, p_session, coalesce(p_product::text, 'none'), md5(v_buyer::text), case when p_monthly then 'monthly' end)));
  if v_done is not null then
    return v_done;
  end if;
  -- a first purchase or booking here: the record class_reserve_v1 makes for a guest, for a class open to them only
  if v_who.id is null then
    if not exists (select 1 from public.sessions s where s.workspace_id = p_workspace and s.id = p_session
                                                     and public.class_visible_v1(s)) then
      perform public.refuse('DKN01', null, 'this class is not open to you');
    end if;
    insert into public.members (workspace_id, user_id, status, origin, subscription_pct, overage_policy, managed_name)
    values (p_workspace, null, 'exited', 'guest', 0, 'blocked', 'Guest ' || left(gen_random_uuid()::text, 8))
    returning * into v_who;
    insert into public.class_guest_keys (workspace_id, account_id, member_id) values (p_workspace, actor, v_who.id)
    on conflict (workspace_id, account_id) do update set member_id = excluded.member_id;
  end if;
  -- the person's lock, then the session's, taken here as the booking core takes them, so they stay held for the whole
  -- purchase: the attempt below that is rolled back to its savepoint does not let them go between two judgements
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_who.id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace and s.id = p_session for update;
  if v_s.id is null or not public.class_visible_v1(v_s) then
    perform public.refuse('DKN01', null, 'this class is not open to you');
  end if;
  -- one hold per person and class: the pending purchase is resumed from the offer, never held a second time (the same
  -- request is answered above as it was)
  if exists (select 1 from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
              where pp.session_id = v_s.id and pp.state = 'held' and b.member_id = v_who.id) then
    perform public.refuse('DKO08', '{"reason": "purchase_pending"}'::jsonb, 'this person already holds this class unpaid');
  end if;
  -- a place the person already has (or waits for) is answered as it stands: a second one would break the one live
  -- booking per person and session
  select * into v_b from public.session_bookings b
   where b.session_id = v_s.id and b.member_id = v_who.id and b.state in ('booked', 'attended', 'waiting');
  if v_b.id is not null then
    return public.session_request_end(p_workspace, p_request_id, jsonb_build_object('state', v_b.state,
      'booking_id', v_b.id, 'session_id', v_s.id, 'replayed', false));
  end if;
  -- a free class, or one what the person holds pays for, is booked as the directory books it; only "nothing pays for
  -- it" (DKO03) goes on to the purchase, every other refusal of the core stands
  begin
    v_b := public.session_book_core(p_workspace, v_s.id, v_who.id, false);
  exception when sqlstate 'DKO03' then
    v_b := null;
  end;
  if v_b.id is not null then
    return public.session_request_end(p_workspace, p_request_id, jsonb_build_object('state', v_b.state,
      'booking_id', v_b.id, 'session_id', v_s.id, 'replayed', false));
  end if;
  -- at most sessions.class_max_unpaid_purchases unpaid places per person, counted under the person's lock: each hold
  -- keeps a place from everyone else and issues an invoice, so one person cannot hold many classes at once unpaid
  v_max := (public.session_rule_setting(p_workspace, 'sessions.class_max_unpaid_purchases') #>> '{}')::int;
  if (select count(*) from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
       where pp.workspace_id = p_workspace and pp.state = 'held' and b.member_id = v_who.id) >= v_max then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'too_many_unpaid', 'max', v_max),
                          'this person holds as many unpaid places as the business allows');
  end if;
  -- after a hold of any class that ended or was released, the person waits sessions.class_rehold_cooldown_minutes
  -- before the next one: holding and letting go in a loop, of one class or across several, would keep places from the
  -- waiting lists and issue an invoice each time. Per person, not per class, so turning from class to class is bounded.
  v_wait := (public.session_rule_setting(p_workspace, 'sessions.class_rehold_cooldown_minutes') #>> '{}')::int;
  if v_wait > 0 and exists (select 1 from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
                             where pp.workspace_id = p_workspace and pp.state = 'lapsed' and b.member_id = v_who.id
                               and pp.lapsed_at > public.business_now(p_workspace) - make_interval(mins => v_wait)) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'purchase_cooldown', 'minutes', v_wait),
                          'this person let a held place go a moment ago');
  end if;
  -- refused before anything is written: a pass that does not pay for this class, or a purchase this business could not
  -- invoice and credit again when its hold ends
  v_p := public.session_entitlement_product_for_sale(p_workspace, p_product, v_who.id);
  if not public.session_place_product_applies(v_p, v_s) then
    perform public.refuse('DKO07', '{"reason": "product_unknown"}'::jsonb, 'this pass does not pay for this class');
  end if;
  if not (public.feature_effective(p_workspace, 'standaloneInvoicing')
          and public.feature_effective(p_workspace, 'invoiceCreditNotes')) then
    perform public.refuse('DKO08', '{"reason": "payment_needed"}'::jsonb,
                          'a place is bought where its invoice can be issued and credited');
  end if;
  if v_guest then
    -- who the invoice names, complete before anything is held: no place is kept for a sale that cannot be invoiced
    v_missing := array_remove(array[
      case when coalesce(v_buyer ->> 'company', '') = '' and coalesce(v_buyer ->> 'first_name', '') = ''
                and coalesce(v_buyer ->> 'last_name', '') = '' then 'name' end,
      case when coalesce(v_buyer ->> 'street', '') = '' then 'street' end,
      case when coalesce(v_buyer ->> 'city', '') = '' then 'city' end,
      case when coalesce(v_buyer ->> 'country_code', '') !~ '^[A-Za-z]{2}$' then 'country' end], null);
    if cardinality(v_missing) > 0 then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'buyer_incomplete', 'missing', to_jsonb(v_missing)),
                            'an invoice names its buyer, their address and country');
    end if;
    -- an invoice is made out to a customer, not to a guest record. The two markers name this one record and are gone
    -- right after the update; the record keeps no login and no right (members_customer_frozen, members_return_guard)
    if v_who.status = 'exited' then
      perform set_config('deskilo.guest_customer', v_who.id::text, true);
      perform set_config('deskilo.member_return', v_who.id::text, true);
      update public.members set status = 'customer' where id = v_who.id returning * into v_who;
      perform set_config('deskilo.guest_customer', '', true);
      perform set_config('deskilo.member_return', '', true);
      -- numbered as every billing customer is: the books name an account by it
      update public.members set member_number = public.next_document_number(p_workspace, 'member')
       where id = v_who.id and member_number = '';
    end if;
    -- the name, the address and the tax number as confirmed, one left empty included, so an invoice never mixes two
    -- identities; the revision moves only when something changed, so a manager's open edit is not refused for nothing
    insert into public.billing_parties as b (member_id, workspace_id, courtesy, first_name, last_name, company, street,
                                             postal_code, city, subdivision, country_code, vat_id, legal_id, email, phone)
    values (v_who.id, p_workspace, coalesce(v_buyer ->> 'courtesy', ''), coalesce(v_buyer ->> 'first_name', ''),
            coalesce(v_buyer ->> 'last_name', ''), coalesce(v_buyer ->> 'company', ''), v_buyer ->> 'street',
            coalesce(v_buyer ->> 'postal_code', ''), v_buyer ->> 'city', coalesce(v_buyer ->> 'subdivision', ''),
            upper(v_buyer ->> 'country_code'), coalesce(v_buyer ->> 'vat_id', ''), coalesce(v_buyer ->> 'legal_id', ''),
            coalesce(v_buyer ->> 'email', ''), coalesce(v_buyer ->> 'phone', ''))
    on conflict (member_id) do update
       set courtesy = excluded.courtesy, first_name = excluded.first_name, last_name = excluded.last_name,
           company = excluded.company, street = excluded.street, postal_code = excluded.postal_code, city = excluded.city,
           subdivision = excluded.subdivision, country_code = excluded.country_code, vat_id = excluded.vat_id,
           legal_id = coalesce(v_buyer ->> 'legal_id', b.legal_id), email = coalesce(v_buyer ->> 'email', b.email),
           phone = coalesce(v_buyer ->> 'phone', b.phone), revision = b.revision + 1
     where (b.courtesy, b.first_name, b.last_name, b.company, b.street, b.postal_code, b.city, b.subdivision,
            b.country_code, b.vat_id, b.legal_id, b.email, b.phone)
           is distinct from
           (excluded.courtesy, excluded.first_name, excluded.last_name, excluded.company, excluded.street,
            excluded.postal_code, excluded.city, excluded.subdivision, excluded.country_code, excluded.vat_id,
            coalesce(v_buyer ->> 'legal_id', b.legal_id), coalesce(v_buyer ->> 'email', b.email),
            coalesce(v_buyer ->> 'phone', b.phone));
    -- the account reads and pays this customer's invoices through one live grant, as an invited customer does; one
    -- revoked earlier stays revoked and the new purchase gives a new one. The lock is billing_access_accept_v1's.
    perform pg_advisory_xact_lock(hashtextextended(
      'billing_access:' || p_workspace::text || ':' || v_who.id::text || ':' || actor::text, 0));
    insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id,
                                              principal_user_id, accepted_at)
    select p_workspace, v_who.id, gen_random_uuid(), actor, actor, now() -- real time: a link of access
     where not exists (select 1 from public.billing_access_grants g
                        where g.workspace_id = p_workspace and g.financial_subject_id = v_who.id
                          and g.principal_user_id = actor and g.revoked_at is null);
  end if;
  -- held until the hold time ends, at most until the class starts
  v_hold := least(public.business_now(p_workspace) + make_interval(mins => (public.session_rule_setting(p_workspace, 'sessions.appointment_hold_minutes')
                                                 #>> '{}')::int), v_s.starts_at);
  v_b := public.session_book_core(p_workspace, v_s.id, v_who.id, false, false, v_hold);
  -- the sale's invoice is issued on the buyer's action, its issuer the buyer: nothing here waits on a payment provider,
  -- the person pays the invoice afterwards through the payment path, and the hold is a state, not a lock. It is issued
  -- now and not when the payment starts: the payment path (an online claim, a transfer matched to it) pays an issued
  -- invoice, never a draft, so the caps above bound how many a person can cause. The sale's request id is the
  -- purchase's own, per buyer: a client's request id never names another sale.
  v_sale := public.session_entitlement_sell_from(p_workspace, md5('class_buy_sale:' || p_request_id::text || actor::text)::uuid,
                                                 v_who.id, v_p.id, null, v_who, null, p_monthly);
  insert into public.session_place_purchases (workspace_id, session_id, booking_id, entitlement_id, invoice_id, request_id,
                                              amount_minor, currency, hold_until)
  select p_workspace, v_s.id, v_b.id, (v_sale ->> 'entitlement_id')::uuid, i.id, p_request_id, i.total_cents, i.currency,
         v_hold
    from public.invoices i where i.id = (v_sale ->> 'invoice_id')::uuid
  returning * into v_pp;
  return public.session_request_end(p_workspace, p_request_id, public.session_place_purchase_answer(v_pp)
                                    || '{"replayed": false}'::jsonb);
end;
$function$
