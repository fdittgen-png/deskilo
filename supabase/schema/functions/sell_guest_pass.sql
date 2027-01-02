-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sell_guest_pass(p_workspace_id uuid, p_offer_id uuid, p_guest jsonb, p_seat_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_request_id uuid, p_paid boolean DEFAULT false, p_method text DEFAULT ''::text, p_days integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done public.guest_passes;
  v_offer public.guest_pass_offers;
  v_identity jsonb;
  v_member uuid;
  v_units int;
  v_amount int;
  v_period text;
  v_tz text;
  v_vat numeric;
  v_res uuid;
  v_res_ids uuid[] := '{}';
  v_event uuid;
  v_day int;
  v_invoice uuid;
  v_payment uuid;
  v_taken jsonb;
  v_pass uuid;
  v_seller uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'guest passes are sold in the Deskilo app'; end if;
  if p_request_id is null then raise exception 'a request id is required'; end if;
  -- Authorised first: a replay answers only someone who may sell here.
  if not public.feature_effective(p_workspace_id, 'guestPasses') then
    raise exception 'guest passes are off in this space';
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed to sell a guest pass' using errcode = '42501';
  end if;
  select m.id into v_seller from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  -- One sale per request at a time: a concurrent retry waits here and
  -- then replays, instead of failing on the unique request id.
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.guest_passes
   where workspace_id = p_workspace_id and client_request_id = p_request_id;
  if v_done.id is not null then
    return jsonb_build_object('pass_id', v_done.id, 'member_id', v_done.member_id,
      'reservation_ids', to_jsonb(v_done.reservation_ids), 'invoice_id', v_done.invoice_id,
      'payment_event_id', v_done.payment_event_id, 'units', v_done.units,
      'amount_cents', v_done.amount_cents, 'replayed', true);
  end if;
  select * into v_offer from public.guest_pass_offers
   where id = p_offer_id and workspace_id = p_workspace_id and active;
  if v_offer.id is null then raise exception 'unknown guest pass'; end if;
  if p_ends_at <= p_starts_at then raise exception 'the pass ends before it starts'; end if;
  if p_ends_at - p_starts_at > interval '1 day' then
    raise exception 'a pass''s window is one day; more days are its number of days';
  end if;
  if coalesce(p_days, 0) < 1 or p_days > 31 then raise exception 'a pass lasts 1 to 31 days'; end if;
  if v_offer.unit = 'hour' and p_days <> 1 then
    raise exception 'an hourly pass is for one day';
  end if;

  v_identity := public.managed_identity_clean(p_guest);
  if public.managed_identity_name(v_identity) = '' then
    raise exception 'a guest needs a name';
  end if;

  v_units := case v_offer.unit when 'hour'
               then ceil(extract(epoch from (p_ends_at - p_starts_at)) / 3600.0)::int
               else p_days end;
  v_amount := v_units * v_offer.price_cents;
  select timezone into v_tz from public.workspaces where id = p_workspace_id;
  v_period := to_char(p_starts_at at time zone v_tz, 'YYYY-MM');

  -- The guest's customer record, one per sale: an invoice covers one
  -- customer record and month (create_invoice), so a guest who comes back
  -- in the same month gets a record, a booking and an invoice per pass.
  -- The passes of one person are found by their e-mail.
  insert into public.members
    (workspace_id, user_id, is_admin, status, managed_identity, managed_by,
     managed_access, managed_name, origin, subscription_pct, overage_policy,
     customer_capacity)
  values (p_workspace_id, null, false, 'active',
          public.managed_identity_public(v_identity), auth.uid(), '{}'::jsonb,
          public.managed_identity_name(v_identity), 'guest', 0, 'blocked',
          -- a guest without a company buys as a consumer; with one, the
          -- capacity is unknown until someone states it, as for a member
          case when coalesce(v_identity->>'company', '') = '' then 'consumer' end)
  returning id into v_member;
  update public.members set member_number = public.next_document_number(p_workspace_id, 'member')
   where id = v_member and member_number = '';
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (v_member, p_workspace_id, v_identity);
  -- As for any profile someone creates for a person (create_managed_member):
  -- who wrote the guest's personal data is logged.
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  values (p_workspace_id, v_seller, v_member, 'profile');

  -- The pass is the guest's entitlement: it grants the half-days its window
  -- covers (two per local day, month by month), so the quota a member's
  -- booking is held to lets the sold window through and nothing more.
  insert into public.quota_extensions (workspace_id, member_id, period, half_days)
  select p_workspace_id, v_member, to_char((p_starts_at at time zone v_tz) + make_interval(days => n), 'YYYY-MM'),
         least(100, 2 * count(*))::int
    from generate_series(0, p_days - 1) n
   group by 3;

  -- the place, under the seller's own booking rights and the space's rules
  -- one booking per day, the same local window each day
  perform set_config('deskilo.guest_pass_booking', v_member::text, true);
  for v_day in 0 .. p_days - 1 loop
    v_event := public.admin_create_reservation_for(p_workspace_id, v_member, p_seat_id,
      ((p_starts_at at time zone v_tz) + make_interval(days => v_day)) at time zone v_tz,
      ((p_ends_at at time zone v_tz) + make_interval(days => v_day)) at time zone v_tz, null);
    select reservation_id into v_res from public.events where id = v_event;
    v_res_ids := v_res_ids || v_res;
    -- A booking made for a member waits for that member's yes; a guest has
    -- no account to say it, and bought the pass at the desk: the sale is
    -- the yes, so the booking stands as made.
    update public.events set status = 'applied' where id = v_event and status = 'pending';
  end loop;

  perform set_config('deskilo.guest_pass_booking', '', true);

  -- the charge and its invoice
  v_vat := case when v_offer.vat_rate_id is null
                then public.workspace_default_vat_percent(p_workspace_id, (p_starts_at at time zone v_tz)::date)
                else public.vat_rate_percent_at(v_offer.vat_rate_id, (p_starts_at at time zone v_tz)::date) end;
  if v_amount > 0 then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period,
       occurred_on, vat_percent, supply_class)
    values (p_workspace_id, v_member, 'charge', 'service', v_amount,
            v_offer.name || ' × ' || v_units, v_period,
            (p_starts_at at time zone v_tz)::date, v_vat, 'general');
    v_invoice := public.create_invoice(p_workspace_id, v_member, v_period, null, true, 'full');
    if p_paid then
      -- Taken on the invoice, for what it asks: confirmed, it settles the invoice here; waiting for a second person, it
      -- names the invoice and settles it when that person says yes. Refused, it takes the whole sale back.
      v_taken := public.take_invoice_payment_v1(p_workspace_id, v_invoice, public.invoice_still_due_cents(v_invoice)::int,
                                                coalesce(p_method, ''), null, v_offer.name, p_request_id);
      -- a booked payment is told by its credit; one that waits by its own request
      v_payment := coalesce((select l.event_id from public.ledger_entries l where l.id = (v_taken ->> 'payment_id')::uuid),
                            (v_taken ->> 'waiting_event_id')::uuid);
    end if;
  end if;

  insert into public.guest_passes
    (workspace_id, offer_id, member_id, client_request_id, unit, units, unit_price_cents,
     amount_cents, starts_at, ends_at, reservation_ids, invoice_id, payment_event_id, sold_by)
  values (p_workspace_id, v_offer.id, v_member, p_request_id, v_offer.unit, v_units,
          v_offer.price_cents, v_amount, p_starts_at,
          ((p_ends_at at time zone v_tz) + make_interval(days => p_days - 1)) at time zone v_tz,
          v_res_ids, v_invoice, v_payment, auth.uid())
  returning id into v_pass;

  return jsonb_build_object('pass_id', v_pass, 'member_id', v_member,
    'reservation_ids', to_jsonb(v_res_ids), 'invoice_id', v_invoice, 'payment_event_id', v_payment,
    'units', v_units, 'amount_cents', v_amount, 'replayed', false);
end;
$function$
