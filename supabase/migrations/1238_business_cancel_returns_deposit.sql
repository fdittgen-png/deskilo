-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one issuing-gate row; one nullable booking column; one nullable deposit column; session_cancel_core and
--  session_deposit_issue restated; the cancel answers one key more, which an app of the last release does not read;
--  two new commands for the business's cancel sheet)
--
-- Whoever cancels decides what an appointment's deposit becomes.
--   * The side that cancelled is the server's to know, from the caller: the business when the caller is not the
--     booked person and holds the right to manage the reservations or the services; the person otherwise (themselves,
--     their assistant, a job). The booking records it (session_bookings.cancelled_side). No client says which side it is.
--   * A cancellation by the business never costs the person: it is never late, so a paid deposit is returned in full
--     by a credit note (1196's path) and a pass use is given back, whatever the deadline and the owner's treatment. A
--     cancellation by the person keeps 1196's rule.
--   * Arrhes: where the business's country says an appointment's deposit is arrhes (the issuing gate
--     appointment_deposit_arrhes, seeded for France), the business that cancels owes the person as much again. The
--     business's cancel sheet offers that compensation, prefilled with the deposit and editable down to nothing; it is
--     issued as a credit note of the deposit invoice, one line outside the scope of VAT, settled with the person as any
--     credit note is. Elsewhere the deposit is returned and nothing more is offered.
--   * The deposit's document line follows the country's wording: "Arrhes : <service>" where the deposit is arrhes,
--     "Acompte : <service>" (and each language's own word) elsewhere.
--   * session_business_cancel_offer_v1 says what the sheet offers; session_cancel_for_business_v1 cancels and, asked,
--     issues the compensation, in one transaction. The amounts are said only to whoever issues invoices.
-- Refusals: DKN01 the sessions are off; DKO09 unknown (no such booking, one already cancelled, or not one the business
-- cancels: the person's own); DKO10 a request id reused with another compensation; DKO08 compensation (not arrhes, no paid deposit, more than the deposit, or the right to issue invoices or the
-- credit notes missing).

-- ── 1. the country says arrhes ──────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'FR', 'appointment_deposit_arrhes', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'An appointment''s deposit is arrhes (Code de la consommation L214-1: a sum paid in advance is arrhes unless the contract says otherwise): the document calls it Arrhes, the person who cancels loses it, and the business that cancels returns it and owes as much again', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether an appointment's deposit is arrhes for [p_workspace_id]: the issuing gate of its country, key
-- appointment_deposit_arrhes, in force on the business's day. False where the country names none.
create or replace function public.deposit_is_arrhes(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.workspaces w
                     join public.tax_reference t
                       on t.domain = 'issuing_gate' and t.key = 'appointment_deposit_arrhes'
                      and t.country = upper(btrim(coalesce(w.country_code, '')))
                      and t.valid_from <= public.workspace_today(w.id)
                      and (t.valid_to is null or t.valid_to > public.workspace_today(w.id))
                    where w.id = p_workspace_id
                    order by t.valid_from desc limit 1), false)
$fn$;
revoke execute on function public.deposit_is_arrhes(uuid) from public, anon, authenticated;

-- ── 2. what the booking and the deposit remember ────────────────────────────────────────────────────────────────────
-- audience: all row readers (which side cancelled is as readable as when the booking was cancelled)
alter table public.session_bookings
  add column if not exists cancelled_side text check (cancelled_side in ('person', 'business'));

-- audience: all row readers (the deposit's readers: whoever reads the finances)
alter table public.session_deposits
  add column if not exists compensation_invoice_id uuid,
  add constraint session_deposits_compensation_invoice foreign key (workspace_id, compensation_invoice_id)
    references public.invoices (workspace_id, id);

-- ── 3. the words of the documents ───────────────────────────────────────────────────────────────────────────────────
-- The deposit line "<word>: <service>" in the language [p_lang] names (fr, de, es, it; English otherwise): [p_arrhes]
-- takes the arrhes word, else each language's ordinary word for a deposit.
create or replace function public.deposit_document_label(p_service text, p_lang text, p_arrhes boolean)
returns text language sql immutable set search_path = '' as $fn$
  select coalesce(
           case when p_arrhes
                then '{"fr": "Arrhes : ", "de": "Anzahlung (Arrhes): ", "es": "Arras: ", "it": "Caparra: "}'::jsonb
                else '{"fr": "Acompte : ", "de": "Anzahlung: ", "es": "Anticipo: ", "it": "Acconto: "}'::jsonb end
             ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_arrhes then 'Deposit (arrhes): ' else 'Deposit: ' end)
         || btrim(coalesce(p_service, ''))
$fn$;
revoke execute on function public.deposit_document_label(text, text, boolean) from public, anon, authenticated;

-- The line of the compensation a business owes when it cancels an appointment whose deposit is arrhes.
create or replace function public.arrhes_compensation_line_label(p_service text, p_lang text)
returns text language sql immutable set search_path = '' as $fn$
  select coalesce('{"fr": "Indemnité d''annulation par le prestataire (arrhes) : ",
                    "de": "Entschädigung für die Absage durch den Anbieter (Arrhes): ",
                    "es": "Indemnización por cancelación del prestador (arras): ",
                    "it": "Indennizzo per annullamento del prestatore (caparra): "}'::jsonb
                    ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Compensation for a cancellation by the business (arrhes): ')
         || btrim(coalesce(p_service, ''))
$fn$;
revoke execute on function public.arrhes_compensation_line_label(text, text) from public, anon, authenticated;

-- The deposit of [p_session]'s appointment for [p_booking]: [p_amount] of the service invoiced to the booking's person as
-- one standalone line at the service's VAT rate, worded as the country names a deposit, issued by [p_actor]; the
-- deposit row that follows it.
-- restates 1186
create or replace function public.session_deposit_issue(p_session public.sessions, p_booking public.session_bookings,
                                                        p_percent int, p_amount bigint, p_actor public.members)
returns public.session_deposits language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_svc public.services;
  v_digits int := public.currency_minor_digits(p_session.currency);
  v_today date := public.workspace_today(p_session.workspace_id);
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_d public.session_deposits;
begin
  select * into v_svc from public.services s where s.workspace_id = p_session.workspace_id and s.id = p_session.service_id;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  values (p_session.workspace_id, p_booking.member_id, v_today, v_today, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
    'line_id', gen_random_uuid(),
    'description', public.deposit_document_label(v_svc.name,
                     (select nullif(w.default_locale, '') from public.workspaces w where w.id = p_session.workspace_id),
                     public.deposit_is_arrhes(p_session.workspace_id)),
    'quantity', '1', 'unit_price', trim_scale(p_amount::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_svc.id, 'vat_rate_id', v_svc.vat_rate_id))))
  returning * into v_draft;
  perform pg_advisory_xact_lock(hashtext(p_session.workspace_id::text));
  v_invoice := public.standalone_invoice_issue_core(p_session.workspace_id, p_actor, v_draft);
  insert into public.session_deposits (workspace_id, session_id, booking_id, invoice_id, percent, amount_minor, currency,
                                       hold_until)
  values (p_session.workspace_id, p_session.id, p_booking.id, v_invoice, p_percent, p_amount, p_session.currency,
          p_session.hold_until)
  returning * into v_d;
  return v_d;
end;
$fn$;
revoke execute on function public.session_deposit_issue(public.sessions, public.session_bookings, int, bigint, public.members)
  from public, anon, authenticated;

-- ── 4. which side cancels ───────────────────────────────────────────────────────────────────────────────────────────
-- The side that cancels the booking of [p_member_id] in [p_workspace_id], from the caller alone: 'business' when the
-- caller is a member of the business other than the booked person, holding the right to manage the reservations or the
-- services, and not acting through an assistant; 'person' otherwise. A job without a caller is the person's side, as
-- before: only a decision of the business is spared the person's late cost.
create or replace function public.session_cancel_side(p_workspace_id uuid, p_member_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select case
           when auth.uid() is not null
            and not public.mcp_is_delegated()
            and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                         and m.status = 'active' and m.id is distinct from p_member_id)
            -- a staff member who cancels their own booking does so as the person
            and not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                             and m.user_id = auth.uid())
            and (public.has_permission(p_workspace_id, 'manageReservations')
                 or public.has_permission(p_workspace_id, 'manageServices'))
           then 'business' else 'person' end
$fn$;
revoke execute on function public.session_cancel_side(uuid, uuid) from public, anon, authenticated;

-- [p_booking_id] cancelled under [p_request_id] for whoever the caller checked may cancel it: the side that cancels
-- recorded; late only when the person cancels after the free cancellation, so a cancellation by the business never
-- costs the person (their pass use comes back, and an appointment's paid deposit is returned by 1196's trigger, which
-- reads cancelled_late); the first person waiting promoted. The app, the assistant and the business's sheet share it.
-- restates 1093
create or replace function public.session_cancel_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_rules jsonb;
  v_late boolean;
  v_side text;
  v_me uuid;
  v_promoted uuid;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel', md5(concat_ws('|', auth.uid(), p_booking_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_b.state = 'cancelled' then
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'state', 'cancelled', 'late', v_b.cancelled_late, 'side', v_b.cancelled_side, 'replayed', false));
  end if;
  select r.rules into v_rules from public.session_rule_versions r
   where r.workspace_id = p_workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
  v_side := public.session_cancel_side(p_workspace_id, v_b.member_id);
  -- late is the person's cost: the business that cancels after the deadline has decided it, the person has not
  v_late := v_side = 'person' and v_b.state = 'booked' and v_b.cancel_deadline is not null and now() > v_b.cancel_deadline;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_bookings
     set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
         cancelled_at = now(), cancelled_by = v_me, cancelled_late = v_late, cancelled_side = v_side
   where id = v_b.id;
  if not v_late or coalesce(v_rules ->> 'late_cost', 'credit') = 'nothing' then
    perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
  end if;
  if v_b.state in ('booked', 'held', 'offered') then
    v_promoted := public.session_promote_first(p_workspace_id, v_s.id);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', 'cancelled', 'late', v_late, 'side', v_side, 'promoted', v_promoted, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_cancel_core(uuid, uuid, uuid) from public, anon, authenticated;

-- ── 5. the compensation the business owes on arrhes ─────────────────────────────────────────────────────────────────
-- The compensation of [p_amount] for the arrhes [p_deposit], whose appointment the business cancelled: a credit note of
-- the deposit invoice, for its person and parties, one line outside the scope of VAT (0 %, category O, with its reason),
-- issued by [p_actor], numbered and signed as the server's credit note is. It names no credited line: it returns no
-- part of the deposit (the deposit's own credit note does), it is the second sum the business owes. Answers its id.
create or replace function public.session_deposit_compensation_issue(p_deposit public.session_deposits,
                                                                     p_actor public.members, p_amount bigint)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_inv public.invoices;
  v_service text;
  v_lang text;
  v_line jsonb;
  v_vat_totals jsonb;
  v_country text;
  v_issuer_name text;
  v_number text;
  v_id uuid := gen_random_uuid();
  v_issued timestamptz := now();
  v_signature text;
begin
  select * into v_inv from public.invoices i where i.id = p_deposit.invoice_id;
  select sv.name into v_service from public.sessions s join public.services sv on sv.id = s.service_id
   where s.id = p_deposit.session_id;
  select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = p_deposit.workspace_id;
  v_line := v_inv.lines -> 0;
  v_line := v_line || jsonb_build_object(
    'label', public.arrhes_compensation_line_label(v_service, v_lang), 'amount_cents', -p_amount,
    'vat_percent', 0, 'vat_category', 'O',
    'commercial', (v_line -> 'commercial') || jsonb_build_object(
      'line_id', md5('session_deposit_compensation:' || p_deposit.id::text)::uuid,
      'unit_price', (v_line #> '{commercial,unit_price}') || jsonb_build_object('basis', 'gross',
        'amount', trim_scale(p_amount::numeric / power(10::numeric, public.currency_minor_digits(p_deposit.currency)))::text),
      'tax_facts', (v_line #> '{commercial,tax_facts}') || jsonb_build_object('category', 'O', 'vat_percent', 0),
      'amounts', (v_line #> '{commercial,amounts}') || jsonb_build_object(
        'net_minor', (-p_amount)::text, 'tax_minor', '0', 'gross_minor', (-p_amount)::text)));
  v_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''),
                        (select w.country_code from public.workspaces w where w.id = p_deposit.workspace_id), '');
  v_vat_totals := jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'O', 'gross_cents', -p_amount,
                    'net_cents', -p_amount, 'vat_cents', 0, 'exemption_reason', public.indemnity_vat_reason(v_lang))
                  || public.vat_components_entry(v_country, 0, -p_amount, 0));
  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  perform pg_advisory_xact_lock(hashtext(p_deposit.workspace_id::text));
  -- the series the owner set up for credit notes, else the invoices' (as invoice_credit_note_whole_core numbers one)
  v_number := public.next_document_number(p_deposit.workspace_id,
    case when public.feature_effective(p_deposit.workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_deposit.workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_line := public.invoice_legacy_line_labels(jsonb_build_array(v_line),
    public.invoice_issue_format_locale(p_deposit.workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_deposit.workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_line::text, (-p_amount)::text, v_inv.currency,
      v_issued::date::text, '', '', '',
      v_inv.parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');
  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at)
  values
    (v_id, p_deposit.workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_line, (-p_amount)::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date,
     public.workspace_today(p_deposit.workspace_id), v_inv.id, v_issued);
  return v_id;
end;
$fn$;
revoke execute on function public.session_deposit_compensation_issue(public.session_deposits, public.members, bigint)
  from public, anon, authenticated;

-- ── 6. the business's cancel sheet ──────────────────────────────────────────────────────────────────────────────────
-- What the business's cancel sheet offers for [p_booking_id]: the deposit's state, whether it is arrhes, and, to
-- whoever issues invoices, its amount and the compensation offered (the deposit's amount where it is paid arrhes and the
-- credit notes are on, else 0). Refused (DKO09 unknown) for a booking the caller does not cancel as the business.
create or replace function public.session_business_cancel_offer_v1(p_workspace_id uuid, p_booking_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member uuid;
  v_d public.session_deposits;
  v_arrhes boolean;
  v_sees boolean := public.has_permission(p_workspace_id, 'issueInvoices');
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select b.member_id into v_member from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.state <> 'cancelled';
  if v_member is null or not public.session_may_act_for(p_workspace_id, v_member)
     or public.session_cancel_side(p_workspace_id, v_member) <> 'business' then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  select * into v_d from public.session_deposits d where d.workspace_id = p_workspace_id and d.booking_id = p_booking_id;
  v_arrhes := v_d.id is not null and public.deposit_is_arrhes(p_workspace_id);
  return jsonb_build_object('booking_id', p_booking_id, 'deposit_state', v_d.state, 'arrhes', v_arrhes,
    'deposit_minor', case when v_sees then v_d.amount_minor end,
    'currency', case when v_sees then v_d.currency end,
    'compensation_minor', case when v_sees and v_arrhes and v_d.state = 'paid'
                                    and public.feature_effective(p_workspace_id, 'invoiceCreditNotes')
                               then v_d.amount_minor else 0 end);
end;
$fn$;
revoke execute on function public.session_business_cancel_offer_v1(uuid, uuid) from public, anon;
grant execute on function public.session_business_cancel_offer_v1(uuid, uuid) to authenticated;

-- [p_booking_id] cancelled by the business under [p_request_id] (session_cancel_core: never late, its deposit returned),
-- and, when [p_compensation_minor] is above 0, the compensation the business owes on arrhes issued as a credit note: at
-- most the deposit, only for paid arrhes, only by whoever issues invoices with the credit notes on. All in one
-- transaction: a refused compensation cancels nothing. The request remembers the amount it was sent with: its replay
-- answers what it did then and issues nothing; the same request id with another amount is refused (DKO10). A booking
-- already cancelled otherwise is refused (DKO09). The answer is the cancellation's, with the compensation's id.
create or replace function public.session_cancel_for_business_v1(p_workspace_id uuid, p_request_id uuid,
                                                                 p_booking_id uuid, p_compensation_minor bigint)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_member uuid;
  v_state text;
  v_prior jsonb;
  v_out jsonb;
  v_d public.session_deposits;
  v_actor public.members;
  v_invoice uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select b.member_id, b.state into v_member, v_state from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or v_member is null or not public.session_may_act_for(p_workspace_id, v_member)
     or public.session_cancel_side(p_workspace_id, v_member) <> 'business' then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  -- this request answered before, under the digest session_cancel_core writes: a replay, which never issues anything
  select r.outcome into v_prior from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id and r.operation = 'cancel'
     and r.digest = md5(concat_ws('|', auth.uid(), p_booking_id)) and r.outcome is not null
   for update;
  if v_prior is not null then
    -- the amount is part of what was asked: another amount under the same request id is another request
    if v_prior ->> 'side' is distinct from 'business'
       or coalesce((v_prior ->> 'compensation_minor')::bigint, -1) <> coalesce(p_compensation_minor, 0) then
      perform public.refuse('DKO10', null, 'this request id already holds another request');
    end if;
    return v_prior || '{"replayed": true}'::jsonb;
  end if;
  -- a booking already cancelled (by the person, or by another request) is no longer the business's to cancel
  if v_state = 'cancelled' then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_out := public.session_cancel_core(p_workspace_id, p_request_id, p_booking_id);
  if coalesce(p_compensation_minor, 0) <> 0 then
    select * into v_d from public.session_deposits d
     where d.workspace_id = p_workspace_id and d.booking_id = p_booking_id for update;
    -- owed only for a cancellation this request made as the business, after which a paid deposit was returned
    -- (1196's trigger)
    if p_compensation_minor < 0 or v_out ->> 'side' is distinct from 'business'
       or (select b.cancelled_side from public.session_bookings b where b.id = p_booking_id) is distinct from 'business'
       or v_d.id is null or v_d.outcome is distinct from 'returned' or v_d.compensation_invoice_id is not null
       or p_compensation_minor > v_d.amount_minor
       or not public.deposit_is_arrhes(p_workspace_id)
       or not public.has_permission(p_workspace_id, 'issueInvoices')
       or not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
      perform public.refuse('DKO08', '{"reason": "compensation"}'::jsonb,
                            'a compensation is owed only on paid arrhes, at most their amount, by whoever issues invoices');
    end if;
    select m.* into v_actor from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
    v_invoice := public.session_deposit_compensation_issue(v_d, v_actor, p_compensation_minor);
    update public.session_deposits set compensation_invoice_id = v_invoice where id = v_d.id;
  end if;
  -- the request keeps the amount it was sent with and what it issued, for its replay
  return public.session_request_end(p_workspace_id, p_request_id, v_out - 'replayed'
    || jsonb_build_object('replayed', false, 'compensation_minor', coalesce(p_compensation_minor, 0),
                          'compensation_invoice_id', v_invoice));
end;
$fn$;
revoke execute on function public.session_cancel_for_business_v1(uuid, uuid, uuid, bigint) from public, anon;
grant execute on function public.session_cancel_for_business_v1(uuid, uuid, uuid, bigint) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1238);
