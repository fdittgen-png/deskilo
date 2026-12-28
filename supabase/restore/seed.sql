-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #1310 S1 — the fixture the restore drill dumps, restores and counts.
--
-- Every pgTAP file in this repository rolls back, so there was nothing
-- on disk to dump: a backup procedure documented in OPERATIONS.md that
-- nobody had ever run. This seed is the one thing that persists, and it
-- is deliberately small and deliberately REAL: two workspaces (so the
-- copy can be checked for tenancy, not only for row counts), a floor
-- plan in each, bookings across two months, and an invoice with the
-- credit ledger row and the match that settle it — the three legs
-- `reconcile_workspace` compares. The first workspace also keeps stock:
-- an item bought on a purchase order, received, billed and delivered to
-- a customer, and one till day that is closed, all through the functions
-- the app calls.
--
-- Shapes follow 22_reconciliation.sql and 23_domain_invariants.sql,
-- which already prove they satisfy the constraints and reconcile clean.
--
-- It lives in `supabase/restore/` and NOT in `supabase/tests/`: the
-- latter is swept by `supabase test db`, which would run this file as
-- a pgTAP test. It has no plan, so that run fails — and because this
-- one commits, it would also leave its rows behind and the drill's own
-- apply would then collide on them. It did exactly that once.
begin;

do $seed$
declare
  u_a uuid := coalesce(nullif(current_setting('deskilo.restore.user_a', true), ''),
      '00000000-0000-4000-8000-00000000d001')::uuid;
  u_b uuid := coalesce(nullif(current_setting('deskilo.restore.user_b', true), ''),
      '00000000-0000-4000-8000-00000000d002')::uuid;
  ws_a uuid; ws_b uuid; m_a uuid; m_b uuid;
  lvl uuid; office uuid; desk uuid; seat_a uuid; seat_b uuid;
  inv uuid; credit uuid;
  supplier uuid := gen_random_uuid(); item uuid := gen_random_uuid();
  main_place uuid; ord uuid; bill uuid; till uuid; till_session uuid; sale jsonb;
  customer_order jsonb;
begin
  -- The profile comes from the trigger on auth.users; never insert it.
  if current_setting('deskilo.restore.precreated_auth', true) is distinct from 'true' then
  insert into auth.users (id, instance_id, aud, role, email,
                          encrypted_password, email_confirmed_at,
                          created_at, updated_at)
  values (u_a, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'restore-a@deskilo.test', '', now(), now(), now()),
         (u_b, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'restore-b@deskilo.test', '', now(), now(), now());
  end if;

  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Restore A', 'FR', 'EUR', 'Europe/Paris', u_a) returning id into ws_a;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Restore B', 'DE', 'EUR', 'Europe/Berlin', u_b) returning id into ws_b;

  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws_a, u_a, true, true) returning id into m_a;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws_b, u_b, true, true) returning id into m_b;

  -- A seat is the bookable unit, and it only exists at the end of a
  -- chain: level → office → desk → seat. One in each workspace.
  insert into public.levels (workspace_id, name) values (ws_a, 'Ground')
  returning id into lvl;
  insert into public.offices (workspace_id, level_id, name, x, y, w, h)
  values (ws_a, lvl, 'Open space', 0, 0, 10, 10) returning id into office;
  insert into public.desks (workspace_id, office_id, x, y, w, h)
  values (ws_a, office, 1, 1, 4, 2) returning id into desk;
  insert into public.seats (workspace_id, desk_id, x, y)
  values (ws_a, desk, 1, 1) returning id into seat_a;

  insert into public.levels (workspace_id, name) values (ws_b, 'Erdgeschoss')
  returning id into lvl;
  insert into public.offices (workspace_id, level_id, name, x, y, w, h)
  values (ws_b, lvl, 'Großraum', 0, 0, 10, 10) returning id into office;
  insert into public.desks (workspace_id, office_id, x, y, w, h)
  values (ws_b, office, 1, 1, 4, 2) returning id into desk;
  insert into public.seats (workspace_id, desk_id, x, y)
  values (ws_b, desk, 1, 1) returning id into seat_b;

  -- Bookings across two months, in both workspaces: a restore that lost
  -- a month or a workspace has to show up as a count.
  insert into public.reservations (workspace_id, seat_id, member_id, starts_at, ends_at)
  values (ws_a, seat_a, m_a,
          date_trunc('month', now()) + interval '3 days 9 hours',
          date_trunc('month', now()) + interval '3 days 17 hours'),
         (ws_a, seat_a, m_a,
          date_trunc('month', now()) - interval '25 days',
          date_trunc('month', now()) - interval '25 days' + interval '4 hours'),
         (ws_b, seat_b, m_b,
          date_trunc('month', now()) + interval '4 days 9 hours',
          date_trunc('month', now()) + interval '4 days 17 hours');

  -- One invoice, settled: invoice ↔ ledger ↔ match, the three legs.
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number,
                               title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature)
  values (ws_a, m_a, m_a, 'RST-1', 'Restore month', '[]'::jsonb, 5000, 'EUR',
          'Member A', 'Restore A', 'Member A', 'sig') returning id into inv;
  insert into public.ledger_entries (workspace_id, member_id, kind, category,
                                     amount_cents, description, period)
  values (ws_a, m_a, 'credit', 'payment', 5000, 'bank transfer',
          to_char(now(), 'YYYY-MM')) returning id into credit;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents,
                                      resolution, credit_ledger_id)
  values (ws_a, inv, 5000, 'exact', credit);

  -- Goods, purchase and till in the first workspace, as its owner.
  update public.workspaces
     set vat_regime = 'vat_registered', vat_regime_confirmed_at = now(), vat_id = 'FR40303265045',
         legal_id = '30326504500014', street = '1 rue de la Reprise', city = 'Paris', postal_code = '75001',
         address = '1 rue de la Reprise, 75001 Paris',
         feature_flags = coalesce(feature_flags, '{}'::jsonb) ||
           '{"services": true, "invoicing": true, "standaloneInvoicing": true, "purchases": true, "purchaseOrders": true,
             "stockManagement": true, "stockReceiving": true, "stockTakeOut": true, "counterReceipts": true,
             "counterTillSessions": true, "billingCustomers": true, "salesOrders": true, "goodsDelivery": true}'::jsonb
   where id = ws_a;
  insert into public.vat_rates (workspace_id, label, percent, category, is_default, group_key)
  values (ws_a, 'Standard', 20, 'S', true, 'standard');
  select id into main_place from public.stock_locations where workspace_id = ws_a and code = 'MAIN';
  insert into public.setting_values (scope, workspace_id, key, value)
  values ('workspace', ws_a, 'counter.fiscal_obligation', '"none"'::jsonb),
         ('workspace', ws_a, 'counter.selling_place', '"MAIN"'::jsonb);
  insert into public.suppliers (id, workspace_id, supplier_number, name, status)
  values (supplier, ws_a, '1', 'Drinks wholesale', 'active');
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
  values (item, ws_a, 'Water', 150, true, 'piece', 'none', true);

  perform set_config('request.jwt.claims',
    json_build_object('sub', u_a::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);

  -- The first movement: twenty-four bottles arrive on their order.
  ord := (public.save_purchase_order_v1(ws_a, gen_random_uuid(), 0, jsonb_build_object(
    'supplier_id', supplier, 'lines', jsonb_build_array(jsonb_build_object(
      'service_id', item, 'quantity', 24, 'unit', 'piece', 'unit_price_cents', 50)))) ->> 'id')::uuid;
  perform public.mark_purchase_order_sent_v1(ws_a, ord,
    (select revision from public.purchase_orders where id = ord), gen_random_uuid());
  perform public.record_receipt_and_put_away_v1(ws_a, ord,
    (select revision from public.purchase_orders where id = ord), public.workspace_today(ws_a),
    '[{"line_no": 1, "quantity": 24}]'::jsonb, 'dock', gen_random_uuid(),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', 24, 'location_id', main_place,
      'cost', jsonb_build_object('state', 'order_price'))));

  bill := (public.save_purchase_draft_v1(ws_a, gen_random_uuid(), 0, jsonb_build_object(
    'kind', 'bill', 'supplier_id', supplier, 'original_reference', 'W-1',
    'lines', jsonb_build_array(jsonb_build_object('description', 'Water', 'gross_cents', 1440,
      'net_cents', 1200, 'tax_cents', 240, 'tax_rate_percent', 20)))) ->> 'purchase_id')::uuid;
  perform public.link_purchase_to_order_v1(ws_a, bill, ord);

  -- The second movement: two bottles leave on a customer's order.
  -- goods are sold only to a customer whose country is said
  update public.profiles set country_code = 'FR' where id = u_a;
  customer_order := public.save_customer_order_draft_v1(ws_a, null, null, m_a, null, null, '', '',
    jsonb_build_array(jsonb_build_object('description', 'Water', 'quantity', '2', 'unit_price', '1.50', 'basis', 'gross',
      'supply', 'goods', 'item_id', item, 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))),
    '{"delivery_mode": "pickup"}'::jsonb);
  perform public.confirm_customer_order_v1(ws_a, (customer_order ->> 'order_id')::uuid, 1, 1);
  perform public.deliver_goods_v1(ws_a, 'order', (customer_order ->> 'order_id')::uuid,
    (select jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id', 'quantity', '2'))
       from public.customer_order_revisions r, jsonb_array_elements(r.lines) l
      where r.order_id = (customer_order ->> 'order_id')::uuid and r.status = 'confirmed'), gen_random_uuid());

  -- One till day: a sale in cash that takes no goods, the till counted, the day closed.
  till := (public.counter_till_save_v1(ws_a, gen_random_uuid(), null, 'Till 1', null, true) ->> 'till_id')::uuid;
  till_session := (public.counter_session_open_v1(ws_a, gen_random_uuid(), till, 10000, null) ->> 'session_id')::uuid;
  sale := public.counter_receipt_draft_v1(ws_a, gen_random_uuid(), null, null, jsonb_build_object(
    'till_id', till, 'lines', jsonb_build_array(jsonb_build_object('description', 'Cloakroom', 'quantity', '1',
      'unit_price', '3.00', 'supply', 'general', 'unit', jsonb_build_object('code', 'unit', 'label', 'unit', 'un_ece_code', 'C62')))));
  perform public.counter_receipt_finalize_v1(ws_a, gen_random_uuid(), (sale ->> 'receipt_id')::uuid, 1,
    jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', 300)));
  perform public.counter_session_close_v1(ws_a, gen_random_uuid(), till_session, 10300, null, null, 0);
  perform public.counter_day_close_v1(ws_a, gen_random_uuid(), null, public.workspace_today(ws_a));

  perform set_config('request.jwt.claims', '', true);
end
$seed$;

commit;
