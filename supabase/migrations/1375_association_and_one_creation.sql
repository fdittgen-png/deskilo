-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release lists the new kind under its code and creates a business as it always did)
-- (one new kind row and its profile, and one new function; no workspace's stored flags or settings move, and the profiles
-- of the seven kinds before it are stated again as they are, so their versions and digests do not change; the seats of the
-- two plans the app ships move onto their desks, no plan of a business does)
--
-- An association is a kind of business of its own: a club, an association or a cooperative with members who pay a fee and
-- a board that decides. It keeps the places off, and proposes what a service company needs for its invoices, the
-- directory and the page of its members, the documents and the events, and neither a payment provider, a public page, quotes nor orders.

insert into public.business_kinds (code, sort_order) values ('association', 60)
on conflict (code) do nothing;

-- ── the profiles ──
-- Every kind whole, so that one place says what a kind switches on. The Demo is written from this block.
-- BEGIN BUSINESS KIND PROFILES (read by dart run tool/build_business_kinds.dart)
update public.business_kinds k set feature_profile = v.profile
  from (values
  ('coworking', '{"placeBooking": true, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true}'::jsonb),
  ('studio', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true, "sessionRequests": true, "sessionRoomReservations": true}'::jsonb),
  ('practice', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}'::jsonb),
  ('salon', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}'::jsonb),
  ('freelancer', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "customerQuotes": true, "serviceFulfilment": true}'::jsonb),
  ('shop', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "stockTakeOut": true, "stockLots": true, "stockReorder": true, "stockItemGroups": true, "stockScanning": true, "stockCounts": true, "counterReceipts": true, "counterTillSessions": true}'::jsonb),
  ('service', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "customerQuotes": true, "serviceFulfilment": true}'::jsonb),
  ('association', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "messagesHub": true, "documents": true, "eventsTab": true, "membersDirectory": true, "memberPage": true}'::jsonb)
  ) v (code, profile)
 where k.code = v.code;
-- END BUSINESS KIND PROFILES

-- ── one request that creates a business with all its answers ──
-- What the request left off is kept with it, so that the same request again is told the same.
-- audience: all row readers
alter table public.workspace_creation_requests
  add column if not exists left_off text[] not null default '{}';
comment on column public.workspace_creation_requests.left_off is
  'The functions the creation asked for and left off because the country has no rules for them (a till)';

-- Creates a business, and its twin when asked, with its kind, its functions, its answers and its place in VAT, in one
-- transaction: whatever one of the called functions refuses leaves nothing behind. Each answer goes through the function
-- that already decides about it; this one holds the order and what is a refusal of the whole.
create function public.create_business_v1(p_client_request_id uuid, p_name text, p_country_code text, p_currency_code text,
  p_timezone text, p_environment text, p_with_twin boolean, p_template_id uuid, p_flags jsonb, p_kind jsonb, p_setup jsonb, p_tax jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_request public.workspace_creation_requests;
  v_id uuid;
  v_ws uuid;
  v_kind jsonb;
  v_left_off text[] := '{}';
  v_regime text := p_tax ->> 'regime';
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'not authenticated');
  end if;
  if p_client_request_id is null then
    perform public.refuse('DKN02', '{"field": "request_id"}'::jsonb, 'a creation needs a request id');
  end if;
  if p_tax is not null and coalesce(v_regime, '') not in ('vat_registered', 'exempt', 'not_subject') then
    perform public.refuse('DKN02', '{"field": "vat_regime"}'::jsonb, 'a new business charges VAT, is exempt as a small one, or is outside it');
  end if;
  -- two of the same request at once: the second waits here, then reads what the first one made
  perform pg_advisory_xact_lock(hashtextextended('create_business:' || auth.uid() || ':' || p_client_request_id, 0));
  select * into v_request from public.workspace_creation_requests r
   where r.created_by = auth.uid() and r.client_request_id = p_client_request_id;
  if v_request.created_workspace_id is not null then
    return jsonb_build_object('workspace_id', v_request.created_workspace_id, 'replayed', true, 'left_off', to_jsonb(v_request.left_off));
  end if;

  v_id := public.create_workspace_once(p_client_request_id, p_name, p_country_code, p_currency_code, p_timezone,
    coalesce(p_environment, 'dev'), coalesce(p_with_twin, false), p_flags, p_template_id);

  for v_ws in select w.id from public.workspaces s join public.workspaces w on w.id = s.id or w.pair_id = s.pair_id
               where s.id = v_id order by w.id <> v_id loop
    v_kind := public.apply_business_kind_v1(v_ws, p_client_request_id, p_kind ->> 'kind', coalesce(p_kind ->> 'more_kinds', ''),
      (p_kind ->> 'profile_version')::int, p_kind ->> 'profile_digest', coalesce(p_kind -> 'flags', '{}'::jsonb), null,
      nullif(p_kind ->> 'shop_type', ''));
    -- there the refusal is an answer, so that it can be recorded; here it takes the business with it
    if v_kind ->> 'kind_stage' = 'refused' then
      perform public.refuse('DKX11', jsonb_build_object('problem', v_kind ->> 'refusal'), 'the kind of business changed since it was read');
    end if;
    if v_ws = v_id then
      select coalesce(array_agg(k order by k), '{}') into v_left_off from jsonb_array_elements_text(v_kind -> 'left_off') k;
    end if;
    -- The three seeded fees are shares of a coworking space. Without places there is one fee for everybody, nothing until
    -- the owner says how much; a template brings its own. Written here because the money of the business may be off.
    if p_template_id is null and not public.feature_effective(v_ws, 'placeBooking') then
      delete from public.fee_bands b where b.workspace_id = v_ws;
      insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (v_ws, 0, 100, 0, 0);
    end if;
    if jsonb_typeof(p_setup) = 'object' then
      perform public.setup_journey_write(v_ws, p_setup -> 'answers', coalesce(p_setup -> 'levels', '{}'::jsonb), null, p_client_request_id,
        p_setup -> 'answer_sources', p_setup -> 'level_sources',
        (select coalesce(array_agg(q), '{}') from jsonb_array_elements_text(coalesce(p_setup -> 'undecided', '[]'::jsonb)) q),
        (p_setup ->> 'catalogue_version')::int);
    end if;
    if p_tax is not null then
      update public.workspaces w set vat_regime = v_regime, vat_regime_confirmed_at = now() where w.id = v_ws;
      if v_regime = 'vat_registered' then
        perform public.set_vat_rates(v_ws, p_tax -> 'rates');
      end if;
    end if;
  end loop;

  update public.workspace_creation_requests r set left_off = v_left_off
   where r.created_by = auth.uid() and r.client_request_id = p_client_request_id;
  return jsonb_build_object('workspace_id', v_id, 'replayed', false, 'left_off', to_jsonb(v_left_off));
end;
$fn$;
revoke execute on function public.create_business_v1(uuid, text, text, text, text, text, boolean, uuid, jsonb, jsonb, jsonb, jsonb) from public, anon;
grant execute on function public.create_business_v1(uuid, text, text, text, text, text, boolean, uuid, jsonb, jsonb, jsonb, jsonb) to authenticated;

-- ── the chairs of the two plans the app ships ──
-- A seat is six cells wide and four deep. The second seat of each desk stood two cells over the edge, and the plan editor
-- refused to move a desk like that. Both stand on it now, side by side, as in supabase/templates.
update public.workspace_templates t set floor_plan = v.plan
  from (values
  ('tiny', $tpl$[{"name": "Ground floor", "sort_order": 0, "bookable_as_whole": false, "price_cents": 0, "background_path": "", "site": null, "images": [], "offices": [{"name": "Main room", "color": 0, "bookable_as_whole": true, "price_cents": 0, "x": 0, "y": 0, "w": 40, "h": 24, "desks": [{"name": "Desk 1", "x": 2, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "A1", "x": 3, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "A2", "x": 9, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}, {"name": "Desk 2", "x": 22, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "B1", "x": 23, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "B2", "x": 29, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}]}]}, {"name": "First floor", "sort_order": 1, "bookable_as_whole": false, "price_cents": 0, "background_path": "", "site": null, "images": [], "offices": [{"name": "Upper room", "color": 0, "bookable_as_whole": true, "price_cents": 0, "x": 0, "y": 0, "w": 40, "h": 24, "desks": [{"name": "Desk 3", "x": 2, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "C1", "x": 3, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "C2", "x": 9, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}, {"name": "Desk 4", "x": 22, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "D1", "x": 23, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "D2", "x": 29, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}]}]}]$tpl$::jsonb),
  ('association_fr', $tpl$[{"name": "Rez-de-chaussée", "sort_order": 0, "bookable_as_whole": false, "price_cents": 0, "background_path": "", "site": null, "images": [], "offices": [{"name": "Salle principale", "color": 0, "bookable_as_whole": true, "price_cents": 0, "x": 0, "y": 0, "w": 40, "h": 24, "desks": [{"name": "Table 1", "x": 2, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "A1", "x": 3, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "A2", "x": 9, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}, {"name": "Table 2", "x": 22, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "B1", "x": 23, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "B2", "x": 29, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}]}]}, {"name": "Étage", "sort_order": 1, "bookable_as_whole": false, "price_cents": 0, "background_path": "", "site": null, "images": [], "offices": [{"name": "Salle du haut", "color": 0, "bookable_as_whole": true, "price_cents": 0, "x": 0, "y": 0, "w": 40, "h": 24, "desks": [{"name": "Table 3", "x": 2, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "C1", "x": 3, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "C2", "x": 9, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}, {"name": "Table 4", "x": 22, "y": 2, "w": 14, "h": 8, "bookable_as_whole": true, "price_cents": 0, "seats": [{"name": "D1", "x": 23, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}, {"name": "D2", "x": 29, "y": 4, "orientation": "n", "chair": "standard", "amenities": [], "accessories": []}]}]}]}]$tpl$::jsonb)
  ) v (key, plan)
 where t.key = v.key and t.owner_workspace_id is null;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1375);
