-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one nullable column more on the invoice draft and on the invoice; an app of the last release does not read it.)
--
-- The invoice of an order says how the order will be paid.
--
--   * standalone_invoice_drafts and invoices take payment_method: a word of payment_method_ids(), or null when no method
--     is known. An invoice issued before, and one without an order, has none.
--   * prepare_order_invoice_v1 takes the method from the header of the revision in force each time it prepares the draft,
--     so an amendment that agreed on another method is followed.
--   * standalone_invoice_issue_core copies it from the draft to the invoice. It is written beside the signed facts and
--     belongs to none of them: verify_invoice_signature reads the same content as before, and no stored invoice changes.
--   * The method states what was agreed. It charges no fee and starts no payment.

-- ── how an invoice will be paid ─────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads a draft or an invoice reads how it will be paid, as its due date)
alter table public.standalone_invoice_drafts add column payment_method text
  constraint standalone_invoice_drafts_payment_method_check
  check (payment_method is null or payment_method = any (public.payment_method_ids()));
comment on column public.standalone_invoice_drafts.payment_method is
  'How the order behind this draft will be paid: a word of payment_method_ids(), taken from the order. Null: none.';

alter table public.invoices add column payment_method text
  constraint invoices_payment_method_check
  check (payment_method is null or payment_method = any (public.payment_method_ids()));
comment on column public.invoices.payment_method is
  'How this invoice will be paid: a word of payment_method_ids(), copied from its draft at issue and never changed. Null: none known. Not part of the signed content.';

-- ── the two writers ─────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the draft of an order carries the method of the revision in force, when it is made and each time it is prepared again
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.prepare_order_invoice_v1(uuid, uuid, date, date)'::regprocedure),
    $o$       payment_term_profile_id)
    values (p_workspace_id, v_o.subject_member_id, p_service_date, p_due_on, v_rev.buyer_reference, v_rev.lines, v_o.id,
            v_rev.payment_term_profile_id)
    returning * into v_draft;
  else
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id
$o$,
    $n$       payment_term_profile_id, payment_method)
    values (p_workspace_id, v_o.subject_member_id, p_service_date, p_due_on, v_rev.buyer_reference, v_rev.lines, v_o.id,
            v_rev.payment_term_profile_id, v_rev.header ->> 'payment_method')
    returning * into v_draft;
  else
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id, payment_method = v_rev.header ->> 'payment_method'
$n$);
  if v_def is null then raise exception '1289: prepare_order_invoice_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the invoice copies it beside its due date: the signature is worked out before, over the facts it always covered
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)'::regprocedure),
    $o$     kind, signature_algo, source, service_date, due_on)
  values
    (v_id, p_workspace_id, v_subject.id, p_actor.id, v_number, null,
     p_draft.service_date::text, v_lines, v_total::int, v_ws.currency_code,
     v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name, v_signature,
     null, '', null, v_parties, v_vat_totals,
     'full', 7, 'standalone', p_draft.service_date, p_draft.due_on);
$o$,
    $n$     kind, signature_algo, source, service_date, due_on, payment_method)
  values
    (v_id, p_workspace_id, v_subject.id, p_actor.id, v_number, null,
     p_draft.service_date::text, v_lines, v_total::int, v_ws.currency_code,
     v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name, v_signature,
     null, '', null, v_parties, v_vat_totals,
     'full', 7, 'standalone', p_draft.service_date, p_draft.due_on, p_draft.payment_method);
$n$);
  if v_def is null then raise exception '1289: standalone_invoice_issue_core anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1289);
