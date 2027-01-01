-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Every line the server writes about a deposit is in the language of the paper it stands on.
--
--   * document_language_for answers the language an invoice to this customer is frozen in when it is issued
--     (invoice_legal_language_freeze): what the place of the seller requires, else the customer's own where the country allows it,
--     else the language of the business, else the first language of the country.
--   * The deposit invoice of a quote, of an order and of an appointment, the line that takes a deposit off, the pair of a rate that
--     changed since, the remainder of an appointment, a cancellation indemnity and a compensation are worded in it. Until now they
--     were in the language of the business, in English where it had chosen none.
--   * An invoice that was issued keeps its words.

create function public.document_language_for(p_workspace_id uuid, p_member_id uuid, p_parties jsonb default '{}'::jsonb)
returns text language sql stable security definer set search_path to 'public' as $fn$
  select public.invoice_document_language(w.id, p_member_id,
           coalesce(nullif(p_parties #>> '{seller,country}', ''), public.member_issuer_country(w.id, p_member_id)),
           coalesce(nullif(p_parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
           public.workspace_today(w.id))
    from public.workspaces w where w.id = p_workspace_id
$fn$;
comment on function public.document_language_for(uuid, uuid, jsonb) is
  'The language an invoice to this customer would be issued in today, the one its own lines are worded in.';
revoke execute on function public.document_language_for(uuid, uuid, jsonb) from public, anon, authenticated;

-- the text p_old of a function replaced by p_new; it stops unless p_old stands in it exactly once
create or replace function pg_temp.reword(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v_def text := pg_get_functiondef(p_function::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) then
    raise exception 'the text to replace does not stand exactly once in %: %', p_function, left(p_old, 120) using errcode = 'P0001';
  end if;
  execute replace(v_def, p_old, p_new);
end;
$fn$;

do $do$
begin
  perform pg_temp.reword('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts, jsonb, text)',
    $a$public.deposit_deduction_label(v_inv.number, nullif(w.default_locale, ''),$a$,
    $a$public.deposit_deduction_label(v_inv.number, public.document_language_for(w.id, p_draft.subject_member_id),$a$);
  perform pg_temp.reword('public.deposit_rate_pairs(public.standalone_invoice_drafts, jsonb, jsonb, text)',
    $a$v_part.percent, nullif(v_ws.default_locale, '')),$a$,
    $a$v_part.percent, public.document_language_for(v_ws.id, p_draft.subject_member_id)),$a$);
  perform pg_temp.reword('public.quote_deposit_draft_lines(public.customer_quotes, uuid, numeric, bigint)',
    $a$nullif(w.default_locale, '') into v_currency, v_lang$a$,
    $a$public.document_language_for(w.id, p_quote.subject_member_id) into v_currency, v_lang$a$);
  perform pg_temp.reword('public.order_deposit_draft_lines(public.customer_orders, uuid, numeric, bigint)',
    $a$nullif(w.default_locale, '') into v_digits, v_lang$a$,
    $a$public.document_language_for(w.id, p_order.subject_member_id) into v_digits, v_lang$a$);
  perform pg_temp.reword('public.session_deposit_issue(public.sessions, public.session_bookings, integer, bigint, public.members)',
    $a$(select nullif(w.default_locale, '') from public.workspaces w where w.id = p_session.workspace_id)$a$,
    $a$public.document_language_for(p_session.workspace_id, p_booking.member_id)$a$);
  perform pg_temp.reword('public.session_deposit_remainder(uuid)',
    $a$    select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = v_s.workspace_id;$a$,
    $a$    select public.document_language_for(v_s.workspace_id, public.member_record_kept(b.member_id)) into v_lang
      from public.session_bookings b where b.id = v_d.booking_id;$a$);
  -- these two are issued with the parties of the deposit invoice, so the seller's place is the one it names
  perform pg_temp.reword('public.session_deposit_indemnity_issue(public.session_deposits, public.members)',
    $a$  select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = p_deposit.workspace_id;$a$,
    $a$  v_lang := public.document_language_for(p_deposit.workspace_id, v_inv.member_id, v_inv.parties);$a$);
  perform pg_temp.reword('public.session_deposit_compensation_issue(public.session_deposits, public.members, bigint)',
    $a$  select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = p_deposit.workspace_id;$a$,
    $a$  v_lang := public.document_language_for(p_deposit.workspace_id, v_inv.member_id, v_inv.parties);$a$);
end;
$do$;

select public.set_deskilo_schema_version(1585);
