-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one setting; two issuing-gate rows; five nullable deposit columns; the person's sessions name their origin; a
--  reschedule; two triggers; one assistant operation; book_appointment_once keeps its parameters and its answer)
--
-- #3637 (v3, studio S8, last slice) -- what becomes of an appointment's deposit once it is paid, and moving or cancelling
-- an appointment.
--   * The remainder: when the appointment took place (its session completed with the person attended), the frozen
--     price less the deposit paid is invoiced as one standalone line of the service at its VAT rate, naming the deposit
--     invoice ("Balance: <service> (deposit invoice no. N)", in the business's language). The deposit and the remainder
--     add up to the price: nothing is charged twice. A deposit of the whole price leaves no remainder.
--   * A deposit kept: cancelled after the booking's free cancellation (S3's cancel deadline, its late cost not nothing)
--     or not attended (S3's no-show cost not nothing). How it is kept is the owner's choice
--     (sessions.kept_deposit_treatment): kept as invoiced; a credit note of the deposit and a cancellation indemnity
--     outside the scope of VAT; or returned by a credit note. The country suggests one (issuing gates
--     appointment_deposit_kept_invoiced, appointment_deposit_kept_indemnity; returned elsewhere), the app preselects it,
--     and until the owner has chosen (the setting stays empty) the deposit is returned. The choice is a setting: its
--     history names who chose and when.
--   * Cancelled in time, or by the business, the deposit is returned by a credit note. A deposit not yet paid is
--     credited in full and its time freed, as a hold that lapses. A credit note is settled with the person the way any
--     credit note is (refunded or set against an invoice by whoever manages the billing); nothing is refunded
--     automatically.
--   * Cancelling an appointment frees its time: its session is cancelled with its booking.
--   * Rescheduling (reschedule_appointment_once): while the free cancellation lasts, the person's appointment moves to
--     another free time of the same service; the deposit, paid or held, and the frozen price move with it. Under S3's
--     rules: the booking window, the clash and the places count as a new booking does.
--   * The person's sessions (my_sessions_page_v1) name each session's origin, so Me tells an appointment from a class.
--   * The assistant books an appointment for its person (book_appointment) through the same core as the app.
-- Refusals: DKO08 a move refused (not_movable, too_late, deposit_too_late, taken with the next free times); DKN01 the
-- appointments are off.

-- ── 1. the owner's choice ───────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.kept_deposit_treatment', 'enum', '""'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["","kept_invoiced","indemnity","returned"]'::jsonb, 'appointment kept deposit (#3637)', 'How a paid deposit is treated when the appointment is cancelled after its free cancellation or the person does not come: kept as invoiced, credited with a cancellation indemnity outside the scope of VAT, or returned by a credit note. Empty means the owner has not chosen yet: the deposit is then returned.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 2. what a country suggests ──────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'FR', 'appointment_deposit_kept_indemnity', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A paid appointment deposit kept on a late cancellation or a no-show is suggested as a credit note of the deposit and a cancellation indemnity outside the scope of VAT, because an indemnity for a service not performed pays for no supply; the owner confirms it with their accountant before choosing it', false),
('issuing_gate', 'GB', 'appointment_deposit_kept_invoiced', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'A paid appointment deposit kept on a late cancellation or a no-show is suggested to stay as invoiced, because the deposit already paid for the booked service; the owner confirms it with their accountant before choosing it', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── 3. what became of a paid deposit ────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (the deposit's readers: whoever reads the finances)
alter table public.session_deposits
  add column if not exists outcome text check (outcome in ('applied', 'kept_invoiced', 'indemnity', 'returned')),
  add column if not exists outcome_at timestamptz,
  add column if not exists remainder_invoice_id uuid,
  add column if not exists indemnity_invoice_id uuid,
  add column if not exists outcome_problem text check (char_length(outcome_problem) <= 300),
  add constraint session_deposits_outcome_at check ((outcome is null) = (outcome_at is null)),
  add constraint session_deposits_remainder_invoice foreign key (workspace_id, remainder_invoice_id)
    references public.invoices (workspace_id, id),
  add constraint session_deposits_indemnity_invoice foreign key (workspace_id, indemnity_invoice_id)
    references public.invoices (workspace_id, id);

-- The treatment of a paid deposit kept by [p_workspace_id]: the owner's choice, returned until there is one.
create or replace function public.deposit_kept_treatment(p_workspace_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce(nullif(public.setting_value(p_workspace_id, 'sessions.kept_deposit_treatment') #>> '{}', ''), 'returned')
$fn$;
revoke execute on function public.deposit_kept_treatment(uuid) from public, anon, authenticated;

-- The words of the documents, in the language [p_lang] names (fr, de, es, it; English otherwise).
create or replace function public.remainder_line_label(p_service text, p_number text, p_lang text)
returns text language sql immutable set search_path = '' as $fn$
  select format(coalesce('{"fr": "Solde : %s (acompte facturé n° %s)", "de": "Restbetrag: %s (Anzahlungsrechnung Nr. %s)",
                           "es": "Saldo: %s (factura de anticipo n.º %s)", "it": "Saldo: %s (fattura di acconto n. %s)"}'::jsonb
                  ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Balance: %s (deposit invoice no. %s)'),
                btrim(coalesce(p_service, '')), btrim(coalesce(p_number, '')))
$fn$;
revoke execute on function public.remainder_line_label(text, text, text) from public, anon, authenticated;

create or replace function public.indemnity_line_label(p_service text, p_lang text)
returns text language sql immutable set search_path = '' as $fn$
  select coalesce('{"fr": "Indemnité d''annulation : ", "de": "Stornoentschädigung: ", "es": "Indemnización por cancelación: ",
                    "it": "Indennizzo di cancellazione: "}'::jsonb
                    ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Cancellation indemnity: ') || btrim(coalesce(p_service, ''))
$fn$;
revoke execute on function public.indemnity_line_label(text, text) from public, anon, authenticated;

create or replace function public.indemnity_vat_reason(p_lang text)
returns text language sql immutable set search_path = '' as $fn$
  select coalesce('{"fr": "Hors champ d''application de la TVA", "de": "Nicht steuerbar (außerhalb des Anwendungsbereichs der Umsatzsteuer)",
                    "es": "No sujeto al IVA", "it": "Fuori campo IVA"}'::jsonb
                    ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Outside the scope of VAT')
$fn$;
revoke execute on function public.indemnity_vat_reason(text) from public, anon, authenticated;

-- ── 4. the documents ────────────────────────────────────────────────────────────────────────────────────────────────
-- The cancellation indemnity of [p_deposit]: one line of the deposit's amount, outside the scope of VAT (0 %, category
-- O, with its reason), for the deposit invoice's person and parties, issued by [p_actor], numbered and signed as the
-- server's credit note is. Answers the indemnity invoice.
create or replace function public.session_deposit_indemnity_issue(p_deposit public.session_deposits, p_actor public.members)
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
  v_amount bigint := p_deposit.amount_minor;
begin
  select * into v_inv from public.invoices i where i.id = p_deposit.invoice_id;
  select sv.name into v_service from public.sessions s join public.services sv on sv.id = s.service_id
   where s.id = p_deposit.session_id;
  select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = p_deposit.workspace_id;
  v_line := v_inv.lines -> 0;
  v_line := v_line || jsonb_build_object(
    'label', public.indemnity_line_label(v_service, v_lang), 'amount_cents', v_amount,
    'vat_percent', 0, 'vat_category', 'O',
    'commercial', (v_line -> 'commercial') || jsonb_build_object(
      'line_id', md5('session_deposit_indemnity:' || p_deposit.id::text)::uuid,
      'unit_price', (v_line #> '{commercial,unit_price}') || jsonb_build_object('basis', 'gross',
        'amount', trim_scale(v_amount::numeric / power(10::numeric, public.currency_minor_digits(p_deposit.currency)))::text),
      'tax_facts', (v_line #> '{commercial,tax_facts}') || jsonb_build_object('category', 'O', 'vat_percent', 0),
      'amounts', (v_line #> '{commercial,amounts}') || jsonb_build_object(
        'net_minor', v_amount::text, 'tax_minor', '0', 'gross_minor', v_amount::text)));
  v_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''),
                        (select w.country_code from public.workspaces w where w.id = p_deposit.workspace_id), '');
  v_vat_totals := jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'O', 'gross_cents', v_amount,
                    'net_cents', v_amount, 'vat_cents', 0, 'exemption_reason', public.indemnity_vat_reason(v_lang))
                  || public.vat_components_entry(v_country, 0, v_amount, 0));
  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  perform pg_advisory_xact_lock(hashtext(p_deposit.workspace_id::text));
  v_number := public.next_document_number(p_deposit.workspace_id, 'invoice');
  v_line := public.invoice_legacy_line_labels(jsonb_build_array(v_line),
    public.invoice_issue_format_locale(p_deposit.workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_deposit.workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_line::text, v_amount::text, v_inv.currency,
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
     v_inv.title, v_line, v_amount::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', public.workspace_today(p_deposit.workspace_id),
     public.workspace_today(p_deposit.workspace_id), null, v_issued);
  return v_id;
end;
$fn$;
revoke execute on function public.session_deposit_indemnity_issue(public.session_deposits, public.members)
  from public, anon, authenticated;

-- What becomes of the paid deposit [p_deposit] when its appointment does not take place: [p_kept] (a late cancellation
-- or a no-show the rules charge) applies the owner's treatment, else it is returned. Said once.
create or replace function public.session_deposit_conclude(p_deposit uuid, p_kept boolean)
returns text language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_actor public.members;
  v_treatment text;
  v_credit uuid;
  v_indemnity uuid;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'paid' or v_d.outcome is not null then
    return v_d.outcome;
  end if;
  v_treatment := case when p_kept then public.deposit_kept_treatment(v_d.workspace_id) else 'returned' end;
  select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = v_d.invoice_id;
  if v_treatment in ('indemnity', 'returned') then
    v_credit := public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor,
                  md5('session_deposit_conclude:' || v_d.id::text)::uuid);
  end if;
  if v_treatment = 'indemnity' then
    v_indemnity := public.session_deposit_indemnity_issue(v_d, v_actor);
  end if;
  update public.session_deposits
     set outcome = v_treatment, outcome_at = now(), credit_note_id = coalesce(v_credit, credit_note_id),
         indemnity_invoice_id = v_indemnity
   where id = v_d.id;
  return v_treatment;
end;
$fn$;
revoke execute on function public.session_deposit_conclude(uuid, boolean) from public, anon, authenticated;

-- The remainder of the paid deposit [p_deposit]'s appointment, which took place: the frozen price less the deposit,
-- one standalone line of the service naming the deposit invoice. Said once; where the invoice cannot be issued the
-- deposit says why and nothing else is held up.
create or replace function public.session_deposit_remainder(p_deposit uuid)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_s public.sessions;
  v_svc public.services;
  v_actor public.members;
  v_left bigint;
  v_lang text;
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_problem text;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'paid' or v_d.outcome is not null then
    return v_d.remainder_invoice_id;
  end if;
  select * into v_s from public.sessions s where s.id = v_d.session_id;
  select * into v_svc from public.services s where s.workspace_id = v_s.workspace_id and s.id = v_s.service_id;
  v_left := coalesce(v_s.offered_price_minor, 0) - v_d.amount_minor;
  if v_left > 0 then
    select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = v_d.invoice_id;
    select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = v_s.workspace_id;
    begin
      insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
      select v_s.workspace_id, b.member_id,
             least((v_s.starts_at at time zone w.timezone)::date, public.workspace_today(v_s.workspace_id)),
             public.workspace_today(v_s.workspace_id),
             jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
               'line_id', md5('session_deposit_remainder:' || v_d.id::text)::uuid,
               'description', public.remainder_line_label(v_svc.name,
                                (select i.number from public.invoices i where i.id = v_d.invoice_id), v_lang),
               'quantity', '1',
               'unit_price', trim_scale(v_left::numeric / power(10::numeric, public.currency_minor_digits(v_d.currency)))::text,
               'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
               'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
               'service_id', v_svc.id, 'vat_rate_id', v_svc.vat_rate_id)))
        from public.session_bookings b, public.workspaces w
       where b.id = v_d.booking_id and w.id = v_s.workspace_id
      returning * into v_draft;
      perform pg_advisory_xact_lock(hashtext(v_s.workspace_id::text));
      v_invoice := public.standalone_invoice_issue_core(v_s.workspace_id, v_actor, v_draft);
    exception when sqlstate 'DKI01' then
      get stacked diagnostics v_problem = pg_exception_detail;
      update public.session_deposits set outcome_problem = left('remainder: ' || coalesce(v_problem, ''), 300)
       where id = v_d.id;
      return null;
    end;
  end if;
  update public.session_deposits
     set outcome = 'applied', outcome_at = now(), remainder_invoice_id = v_invoice, outcome_problem = null
   where id = v_d.id;
  return v_invoice;
end;
$fn$;
revoke execute on function public.session_deposit_remainder(uuid) from public, anon, authenticated;

-- The deposit [p_deposit], not yet paid, of an appointment cancelled: as a hold that lapses -- its open online claim
-- withdrawn, its invoice credited in full, the hold ended; money that arrives afterwards is late money.
create or replace function public.session_deposit_release(p_deposit uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_actor public.members;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'held' then
    return;
  end if;
  update public.payment_intents p set claim_withdrawn_at = now()
   where p.workspace_id = v_d.workspace_id and v_d.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
     and p.claim_withdrawn_at is null;
  select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = v_d.invoice_id;
  update public.session_deposits
     set state = 'lapsed', lapsed_at = now(),
         credit_note_id = public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor,
                            md5('session_deposit_lapse:' || v_d.id::text)::uuid)
   where id = v_d.id;
  perform public.session_deposits_follow_settlement(v_d.invoice_id);
end;
$fn$;
revoke execute on function public.session_deposit_release(uuid) from public, anon, authenticated;

-- ── 5. cancelled, attended or not ───────────────────────────────────────────────────────────────────────────────────
-- An appointment's booking cancelled (by the person, the business or the lapse of its hold): its deposit follows S3's
-- rule -- after the free cancellation and charged late, kept by the owner's treatment; otherwise returned; unpaid,
-- released -- and its session is cancelled, so its time is free. A booking moved to another time keeps its deposit.
create or replace function public.appointment_booking_cancelled()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_d public.session_deposits;
  v_cost text;
begin
  if coalesce(current_setting('deskilo.appointment_move', true), '') = new.id::text then
    return null;
  end if;
  select * into v_s from public.sessions s where s.id = new.session_id;
  if v_s.origin is distinct from 'appointment' then
    return null;
  end if;
  select * into v_d from public.session_deposits d where d.booking_id = new.id;
  if v_d.state = 'held' then
    perform public.session_deposit_release(v_d.id);
  elsif v_d.state = 'paid' then
    select r.rules ->> 'late_cost' into v_cost from public.session_rule_versions r
     where r.workspace_id = new.workspace_id and r.service_id = v_s.service_id and r.version = new.rule_version;
    perform public.session_deposit_conclude(v_d.id, coalesce(new.cancelled_late, false) and coalesce(v_cost, 'credit') <> 'nothing');
  end if;
  update public.sessions set state = 'cancelled', state_reason = 'booking_cancelled', hold_until = null
   where id = v_s.id and state in ('scheduled', 'held_for_payment');
  return null;
end;
$fn$;
revoke execute on function public.appointment_booking_cancelled() from public, anon, authenticated;
create trigger appointment_booking_cancelled after update of state on public.session_bookings
  for each row when (new.state = 'cancelled' and old.state is distinct from 'cancelled')
  execute function public.appointment_booking_cancelled();

-- An appointment's session completed: attended, its paid deposit is applied and the remainder invoiced; not attended,
-- the deposit follows S3's no-show rule as a late cancellation does.
create or replace function public.appointment_session_completed()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_b public.session_bookings;
  v_d uuid;
  v_cost text;
begin
  for v_b in select * from public.session_bookings b where b.session_id = new.id and b.state in ('attended', 'no_show')
              order by b.id
  loop
    select d.id into v_d from public.session_deposits d where d.booking_id = v_b.id and d.state = 'paid' and d.outcome is null;
    continue when v_d is null;
    if v_b.state = 'attended' then
      perform public.session_deposit_remainder(v_d);
    else
      select r.rules ->> 'no_show_cost' into v_cost from public.session_rule_versions r
       where r.workspace_id = new.workspace_id and r.service_id = new.service_id and r.version = v_b.rule_version;
      perform public.session_deposit_conclude(v_d, coalesce(v_cost, 'credit') <> 'nothing');
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.appointment_session_completed() from public, anon, authenticated;
create trigger appointment_session_completed after update of state on public.sessions
  for each row when (new.state = 'completed' and old.state is distinct from 'completed' and new.origin = 'appointment')
  execute function public.appointment_session_completed();

-- ── 6. booking and moving ───────────────────────────────────────────────────────────────────────────────────────────
-- The session of capacity one for [p_service_id] at [p_starts_at] with [p_practitioner_id] or, null, anyone: the first
-- practitioner of the free times who has it, in the first free room of the service's kind (none online), the
-- exclusions deciding a race. Null when nobody and no room has it.
create or replace function public.appointment_session_place(p_workspace_id uuid, p_service_id uuid,
                                                            p_practitioner_id uuid, p_starts_at timestamptz)
returns public.sessions language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_t record;
  f record;
  r record;
  v_s public.sessions;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  for f in
    select x.practitioner_id, x.starts_at, x.ends_at
      from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id,
             (p_starts_at at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date) x
     where x.starts_at = p_starts_at
     order by x.rank
  loop
    for r in
      select rm.id, rm.name from public.session_rooms rm join public.services s on s.workspace_id = rm.workspace_id and s.id = p_service_id
       where rm.workspace_id = p_workspace_id and rm.retired_at is null and coalesce(s.delivery, 'on_site') <> 'online'
         and (s.room_kind is null or lower(btrim(rm.kind)) = lower(btrim(s.room_kind)))
      union all
      select null::uuid, null::text from public.services s
       where s.workspace_id = p_workspace_id and s.id = p_service_id and s.delivery = 'online'
      order by 2 nulls first, 1
    loop
      begin
        insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                     buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin, state)
        values (p_workspace_id, p_service_id, f.practitioner_id, r.id, f.starts_at, f.ends_at, v_t.buffer_before,
                v_t.buffer_after, tstzrange(f.starts_at, f.starts_at, '[)'), 1, 'appointment', 'scheduled')
        returning * into v_s;
        return v_s;
      exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
        -- taken meanwhile (another booking committed first, or a place booking holds the room): the next one
        null;
      end;
    end loop;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.appointment_session_place(uuid, uuid, uuid, timestamptz) from public, anon, authenticated;

-- [member]'s appointment for [service] at [starts_at] with [practitioner] or, null, anyone, for whoever the caller checked
-- may book it: the session of capacity one and the booking in it, in one transaction, the price frozen; with a deposit,
-- held until it is paid and its invoice issued; or a refusal with the next free times. The app and the assistant share it.
create or replace function public.appointment_book_core(p_workspace_id uuid, p_request_id uuid, p_service_id uuid,
                                                        p_practitioner_id uuid, p_starts_at timestamptz, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_ws public.workspaces;
  v_t record;
  v_price bigint;
  v_percent int;
  v_deposit bigint := 0;
  v_hold_until timestamptz;
  v_max int;
  v_actor public.members;
  v_s public.sessions;
  v_b public.session_bookings;
  v_d public.session_deposits;
begin
  if p_request_id is null or p_service_id is null or p_starts_at is null or p_member_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'appointment', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  -- the price as it stands now, and the deposit it asks: refused before anything is written where none can be invoiced
  select s.price_cents, coalesce(s.session_deposit_percent,
                                 (public.setting_value(p_workspace_id, 'sessions.appointment_deposit_percent') #>> '{}')::int)
    into v_price, v_percent
    from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  v_deposit := round(coalesce(v_price, 0) * coalesce(v_percent, 0) / 100.0)::bigint;
  if v_deposit > 0 then
    if not public.deposit_invoice_supported(p_workspace_id) then
      perform public.refuse('DKO08', '{"reason": "deposit_unsupported", "missing": "country"}'::jsonb,
                            'a deposit is not invoiced in this country');
    end if;
    if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
      perform public.refuse('DKO08', '{"reason": "deposit_unsupported", "missing": "features"}'::jsonb,
                            'a deposit needs the invoices without a month and their credit notes');
    end if;
    -- the hold ends before the free cancellation does: a time held and let lapse costs what a late cancellation costs
    v_hold_until := now() + make_interval(mins =>
                      (public.setting_value(p_workspace_id, 'sessions.appointment_hold_minutes') #>> '{}')::int);
    if v_hold_until > p_starts_at - make_interval(hours =>
                        (public.session_booking_rules(p_workspace_id, p_service_id) ->> 'cancel_hours')::int) then
      perform public.refuse('DKO08', '{"reason": "deposit_too_late"}'::jsonb,
                            'a time that asks a deposit is held only until its free cancellation ends');
    end if;
    -- at most sessions.appointment_max_unpaid_deposits unpaid deposits per person, under the person's lock S3's core
    -- takes too
    perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
    v_max := (public.setting_value(p_workspace_id, 'sessions.appointment_max_unpaid_deposits') #>> '{}')::int;
    if (select count(*) from public.session_deposits d join public.session_bookings b on b.id = d.booking_id
         where d.workspace_id = p_workspace_id and b.member_id = p_member_id and d.state = 'held') >= v_max then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'deposit_pending', 'max', v_max),
                            'this person holds as many unpaid deposits as the business allows');
    end if;
    -- the deposit invoice is issued on this person's action: its issuer is who books, as a sale's is who sells
    select * into v_actor from public.members m
     where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    if v_actor.id is null then
      perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
    end if;
  end if;
  v_s := public.appointment_session_place(p_workspace_id, p_service_id, p_practitioner_id, p_starts_at);
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, p_service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_b := public.session_book_core(p_workspace_id, v_s.id, p_member_id, false);
  -- the price is frozen once the booking is made: S3's core takes a pass for a priced session, an appointment is paid
  -- by its invoices
  update public.sessions
     set offered_price_minor = v_price, currency = case when v_price is not null then v_ws.currency_code end,
         state = case when v_deposit > 0 then 'held_for_payment' else state end,
         hold_until = case when v_deposit > 0 then v_hold_until end
   where id = v_s.id
  returning * into v_s;
  if v_deposit > 0 then
    update public.session_bookings set state = 'held', held_until = v_s.hold_until where id = v_b.id returning * into v_b;
    v_d := public.session_deposit_issue(v_s, v_b, v_percent, v_deposit, v_actor);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'booking_id', v_b.id, 'state', v_b.state, 'held_until', v_b.held_until,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline,
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'deposit', case when v_d.id is not null then jsonb_build_object('deposit_id', v_d.id, 'invoice_id', v_d.invoice_id,
                 'number', (select i.number from public.invoices i where i.id = v_d.invoice_id),
                 'amount_minor', v_d.amount_minor, 'currency', v_d.currency) end))
    || '{"replayed": false}'::jsonb);
end;
$fn$;
revoke execute on function public.appointment_book_core(uuid, uuid, uuid, uuid, timestamptz, uuid) from public, anon, authenticated;

-- [member]'s appointment, booked by whoever may book for that person in the app (S3's rule): the shared core.
-- restates 1186
create or replace function public.book_appointment_once(p_workspace_id uuid, p_request_id uuid, p_service_id uuid,
                                                        p_practitioner_id uuid, p_starts_at timestamptz, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if p_member_id is null or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  return public.appointment_book_core(p_workspace_id, p_request_id, p_service_id, p_practitioner_id, p_starts_at,
                                      p_member_id);
end;
$fn$;
revoke execute on function public.book_appointment_once(uuid, uuid, uuid, uuid, timestamptz, uuid) from public, anon;
grant execute on function public.book_appointment_once(uuid, uuid, uuid, uuid, timestamptz, uuid) to authenticated;

-- [p_booking_id]'s appointment moved to [p_starts_at] with [p_practitioner_id] or, null, anyone, while its free
-- cancellation lasts: the old session and booking cancelled, a new session and booking under S3's rules, the frozen
-- price and the deposit (paid, or held until the same time) carried over. One request id per intent.
create or replace function public.reschedule_appointment_once(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid,
                                                              p_practitioner_id uuid, p_starts_at timestamptz)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_old public.sessions;
  v_d public.session_deposits;
  v_s public.sessions;
  v_nb public.session_bookings;
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or p_starts_at is null or v_b.id is null
     or not public.session_may_act_for(p_workspace_id, v_b.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  -- a move books a new time: a request of S3's kind book, its digest naming the move
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'move', auth.uid(), p_booking_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at)));
  if v_done is not null then
    return v_done;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_old from public.sessions s where s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_old.origin <> 'appointment' or v_b.state not in ('booked', 'held')
     or v_old.state not in ('scheduled', 'held_for_payment') then
    perform public.refuse('DKO08', '{"reason": "not_movable"}'::jsonb, 'only an appointment still to come is moved');
  end if;
  if v_b.cancel_deadline is not null and now() > v_b.cancel_deadline then
    perform public.refuse('DKO08', '{"reason": "too_late"}'::jsonb, 'an appointment is moved only while its free cancellation lasts');
  end if;
  select * into v_d from public.session_deposits d where d.booking_id = v_b.id for update;
  if v_d.state = 'held' and v_d.hold_until > p_starts_at - make_interval(hours =>
       (public.session_booking_rules(p_workspace_id, v_old.service_id) ->> 'cancel_hours')::int) then
    perform public.refuse('DKO08', '{"reason": "deposit_too_late"}'::jsonb,
                          'a time that asks a deposit is held only until its free cancellation ends');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  -- the old time is given up first, so the new one may overlap it; a refusal below takes all of it back
  perform set_config('deskilo.appointment_move', v_b.id::text, true);
  update public.session_bookings
     set state = 'cancelled', held_until = null, cancelled_at = now(), cancelled_by = v_me, cancelled_late = false
   where id = v_b.id;
  perform set_config('deskilo.appointment_move', '', true);
  update public.sessions set state = 'cancelled', state_reason = 'rescheduled', hold_until = null where id = v_old.id;
  v_s := public.appointment_session_place(p_workspace_id, v_old.service_id, p_practitioner_id, p_starts_at);
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, v_old.service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_nb := public.session_book_core(p_workspace_id, v_s.id, v_b.member_id, false);
  update public.sessions
     set offered_price_minor = v_old.offered_price_minor, currency = v_old.currency,
         state = case when v_d.state = 'held' then 'held_for_payment' else state end,
         hold_until = case when v_d.state = 'held' then v_d.hold_until end
   where id = v_s.id
  returning * into v_s;
  if v_d.state = 'held' then
    update public.session_bookings set state = 'held', held_until = v_d.hold_until where id = v_nb.id returning * into v_nb;
  end if;
  if v_d.id is not null then
    update public.session_deposits set session_id = v_s.id, booking_id = v_nb.id where id = v_d.id;
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'booking_id', v_nb.id, 'state', v_nb.state, 'held_until', v_nb.held_until, 'moved_from', v_b.id,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_nb.rule_version, 'cancel_deadline', v_nb.cancel_deadline,
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency))
    || '{"replayed": false}'::jsonb);
end;
$fn$;
revoke execute on function public.reschedule_appointment_once(uuid, uuid, uuid, uuid, timestamptz) from public, anon;
grant execute on function public.reschedule_appointment_once(uuid, uuid, uuid, uuid, timestamptz) to authenticated;

-- ── 7. the person's sessions name their origin ──────────────────────────────────────────────────────────────────────
-- Restated whole from 1173; each row also names its session's origin (timetable, appointment, single).
-- restates 1173: 1 of 93 lines change
create or replace function public.my_sessions_page_v1(
  p_from timestamptz,
  p_to timestamptz default null,
  p_workspace_id uuid default null,
  p_direction text default 'asc',
  p_after_start timestamptz default null,
  p_after_id uuid default null
)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_page_size int;
  v_max_days int;
  v_to timestamptz := p_to;
  v_rows jsonb;
  v_has_more boolean;
  v_asc boolean;
begin
  if auth.uid() is null then
    raise exception 'sign in to read your sessions' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s sessions' using errcode = 'DKN01', detail = 'assistant';
  end if;
  if p_from is null or p_direction is null or p_direction not in ('asc', 'desc')
     or (p_after_start is null) <> (p_after_id is null) then
    raise exception 'a window has a start, a direction asc or desc, and a cursor names both its start and its id'
      using errcode = 'DKN02', detail = 'sessions_page';
  end if;
  v_asc := p_direction = 'asc';

  -- The installation's personal-page settings, as the reservations page reads them: a missing registry row raises.
  v_page_size := (public.setting_value(null::uuid, 'personal.reservation_page_size') #>> '{}')::int;
  v_max_days := (public.setting_value(null::uuid, 'personal.reservation_max_window_days') #>> '{}')::int;
  if v_to is null then
    v_to := p_from + make_interval(days =>
      (public.setting_value(null::uuid, 'personal.reservation_window_days') #>> '{}')::int);
  end if;
  if v_to <= p_from or v_to - p_from > make_interval(days => v_max_days) then
    raise exception 'the window ends after it starts and spans at most % days', v_max_days
      using errcode = 'DKN02', detail = 'sessions_window';
  end if;

  select coalesce(jsonb_agg(to_jsonb(p) order by
           case when v_asc then p.starts_at end asc, case when v_asc then p.id end asc,
           case when not v_asc then p.starts_at end desc, case when not v_asc then p.id end desc), '[]'::jsonb)
    into v_rows
    from (
      select b.id, b.workspace_id, w.name as workspace_name, b.session_id, b.member_id,
             s.service_id, s.origin, coalesce(v.name, '') as service_name,
             coalesce(pr.display_name, '') as practitioner_name, coalesce(r.name, '') as room_name,
             s.starts_at, s.ends_at, b.state, b.waiting_position, b.offered_until, b.cancel_deadline,
             -- the window of session_check_in_me_v1: none while the business checks people in at the door only, from
             -- the self check-in minutes before the start until the end
             (s.state = 'scheduled' and b.state in ('booked', 'held')
               and public.session_setting_minutes(b.workspace_id, 'sessions.self_check_in_minutes') <> make_interval()
               and now() >= s.starts_at - public.session_setting_minutes(b.workspace_id, 'sessions.self_check_in_minutes')
               and now() <= s.ends_at)
               as can_check_in
        from public.session_bookings b
        join public.members m on m.id = b.member_id and m.workspace_id = b.workspace_id
        join public.sessions s on s.id = b.session_id and s.workspace_id = b.workspace_id
        join public.workspaces w on w.id = b.workspace_id
        left join public.services v on v.id = s.service_id and v.workspace_id = s.workspace_id
        left join public.session_practitioners pr on pr.id = s.practitioner_id and pr.workspace_id = s.workspace_id
        left join public.session_rooms r on r.id = s.room_id and r.workspace_id = s.workspace_id
       where m.user_id = auth.uid()
         and public.feature_effective(b.workspace_id, 'sessions')
         and (p_workspace_id is null or b.workspace_id = p_workspace_id)
         and s.starts_at < v_to and s.ends_at > p_from
         and (p_after_start is null
              or (v_asc and (s.starts_at, b.id) > (p_after_start, p_after_id))
              or (not v_asc and (s.starts_at, b.id) < (p_after_start, p_after_id)))
       order by case when v_asc then s.starts_at end asc, case when v_asc then b.id end asc,
                case when not v_asc then s.starts_at end desc, case when not v_asc then b.id end desc
       limit v_page_size + 1) p;

  -- One row past the page says there is more; it is not returned.
  v_has_more := jsonb_array_length(v_rows) > v_page_size;
  if v_has_more then
    select coalesce(jsonb_agg(e order by n), '[]'::jsonb) into v_rows
      from jsonb_array_elements(v_rows) with ordinality t(e, n)
     where n <= v_page_size;
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'items', v_rows,
    'has_more', v_has_more,
    'next', case when v_has_more then jsonb_build_object(
                   'after_start', v_rows -> (v_page_size - 1) -> 'starts_at',
                   'after_id', v_rows -> (v_page_size - 1) -> 'id')
                 else null end);
end;
$fn$;
revoke execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)
  from public, anon;
grant execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)
  to authenticated;

-- ── 8. the assistant books an appointment ───────────────────────────────────────────────────────────────────────────
-- The person's appointment for [service_id] at [starts_at] with [practitioner_id] or anyone, as the app books it. A time
-- no longer free is refused with the next free times; a service not booked as an appointment with the services that are.
create or replace function public.mcp_op_book_appointment(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_state text;
  v_detail text;
  v_refused jsonb;
begin
  if not public.feature_effective(c.workspace_id, 'sessionAppointments') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.appointment_book_core(c.workspace_id, c.request_id,
      public.mcp_uuid_arg(p_args, 'service_id'), public.mcp_uuid_arg(p_args, 'practitioner_id', false),
      public.mcp_time_arg(p_args, 'starts_at'), c.member_id));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    v_refused := public.mcp_session_refused(v_state, v_detail);
    if v_refused #>> '{data,reason}' = 'taken' then
      v_refused := jsonb_set(v_refused, '{data,next}', coalesce(v_detail::jsonb -> 'next', '[]'::jsonb));
    elsif v_refused #>> '{data,reason}' = 'not_bookable' then
      v_refused := jsonb_set(v_refused, '{data,services}', (
        select coalesce(jsonb_agg(jsonb_build_object('service_id', s.id, 'service', s.name,
                                                     'duration_minutes', s.duration_minutes) order by s.name, s.id), '[]'::jsonb)
          from public.services s
         where s.workspace_id = c.workspace_id and s.offered_as = 'appointment' and s.active
           and s.duration_minutes is not null));
    end if;
    return v_refused;
  end;
end;
$fn$;
revoke execute on function public.mcp_op_book_appointment(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- restates 1141: the assistant's catalogue with book_appointment (dart run tool/build_mcp_contract.dart)
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1196);
