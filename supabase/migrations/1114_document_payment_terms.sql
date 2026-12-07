-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two nullable columns, one new command; anchored patches of invoice_legal_snapshot, standalone_invoice_issue_core,
--  prepare_quote_conversion_v1, amend_customer_quote_v1 and customer_quote_json add the document's profile; an app of the
--  last release never sends one, and its documents keep the customer's profile, as before)
--
-- #4712 -- a quote and a standalone invoice choose their own payment terms.
--   * A quote's draft revision and a standalone invoice draft may name a payment-term profile of the business, an active
--     one; none means the customer's own profile, else the business's default, as before.
--   * set_document_payment_terms_v1 names it (or clears it) while the document is a draft. A sent revision keeps the one
--     it was sent with (customer_quote_frozen); an amendment starts from it.
--   * An invoice issued from a standalone draft freezes the draft's profile in its legal snapshot as `terms`, in place of
--     the customer's: the printed clauses state it. Its due date stays the one confirmed on the draft.
--   * The invoice drafted from an accepted quote takes the profile of the accepted revision.

-- audience: all row readers (who reads a quote or an invoice draft reads the terms it names)
alter table public.customer_quote_revisions
  add column payment_term_profile_id uuid references public.payment_term_profiles (id) on delete restrict;
alter table public.standalone_invoice_drafts
  add column payment_term_profile_id uuid references public.payment_term_profiles (id) on delete restrict;

-- ── naming the document's profile ──────────────────────────────────────────────────────────────────────
create or replace function public.set_document_payment_terms_v1(
  p_workspace_id uuid, p_document text, p_document_id uuid, p_profile_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_rev public.customer_quote_revisions;
  v_draft public.standalone_invoice_drafts;
begin
  if p_document not in ('quote', 'invoice_draft') then
    raise exception 'a quote or an invoice draft names its payment terms' using errcode = 'DKX03', detail = 'document_unknown';
  end if;
  if p_document = 'quote' then
    perform public.customer_quote_actor(p_workspace_id);
  else
    perform public.issuing_member(p_workspace_id);
  end if;
  if not public.feature_effective(p_workspace_id, 'paymentTermProfiles') then
    raise exception 'the payment-term profiles are off' using errcode = 'DKX03', detail = 'feature_disabled';
  end if;
  if p_profile_id is not null and not exists (
       select 1 from public.payment_term_profiles p
        where p.id = p_profile_id and p.workspace_id = p_workspace_id and p.retired_at is null) then
    raise exception 'a payment-term profile belongs to its business' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if p_document = 'quote' then
    select r.* into v_rev from public.customer_quote_revisions r
      join public.customer_quotes q on q.id = r.quote_id
     where q.id = p_document_id and q.workspace_id = p_workspace_id
     order by r.revision desc limit 1
     for update of r;
    if v_rev.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
    if v_rev.status <> 'draft' then
      raise exception 'a sent revision cannot be edited: amend the quote' using errcode = 'DKQ05';
    end if;
    update public.customer_quote_revisions set payment_term_profile_id = p_profile_id where id = v_rev.id;
    return jsonb_build_object('document_id', p_document_id, 'revision', v_rev.revision,
                              'payment_term_profile_id', p_profile_id);
  end if;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.id = p_document_id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_unknown';
  end if;
  if v_draft.status <> 'draft' then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_closed';
  end if;
  -- a draft made from a quote takes the quote's terms: quote_draft_guard refuses it (DKQ09)
  update public.standalone_invoice_drafts set payment_term_profile_id = p_profile_id where id = v_draft.id;
  return jsonb_build_object('document_id', p_document_id, 'revision', v_draft.revision,
                            'payment_term_profile_id', p_profile_id);
end
$fn$;
revoke execute on function public.set_document_payment_terms_v1(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.set_document_payment_terms_v1(uuid, text, uuid, uuid) to authenticated;

-- ── the anchored patches ───────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1114: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text;
begin
  -- invoice_legal_snapshot (1062): the profile the issuing document named wins over the customer's
  v_def := pg_get_functiondef('public.invoice_legal_snapshot(uuid,uuid,jsonb)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'       and (p.id = v_vies.payment_term_profile_id or v_vies.payment_term_profile_id is null and p.is_default);',
    E'       and (p.id = nullif(current_setting(''deskilo.document_terms'', true), '''')::uuid\n'
    || E'            or nullif(current_setting(''deskilo.document_terms'', true), '''') is null\n'
    || E'               and (p.id = v_vies.payment_term_profile_id or v_vies.payment_term_profile_id is null and p.is_default));',
    'the profile in force');
  execute v_def;

  -- standalone_invoice_issue_core (1079): the draft's profile is in force while its invoice is written
  v_def := pg_get_functiondef('public.standalone_invoice_issue_core(uuid,public.members,public.standalone_invoice_drafts)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, E'  insert into public.invoices\n',
    E'  perform set_config(''deskilo.document_terms'', coalesce(p_draft.payment_term_profile_id::text, ''''), true);\n'
    || E'  insert into public.invoices\n', 'the invoice insert');
  v_def := pg_temp.anchor_once(v_def, E'  update public.standalone_invoice_drafts\n',
    E'  perform set_config(''deskilo.document_terms'', '''', true);\n'
    || E'  update public.standalone_invoice_drafts\n', 'the draft closing');
  execute v_def;

  -- prepare_quote_conversion_v1 (0828): the invoice draft takes the accepted revision's profile
  v_def := pg_get_functiondef('public.prepare_quote_conversion_v1(uuid,uuid,date,date)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'purchase_order, lines, origin_quote_id)\n',
    E'purchase_order, lines, origin_quote_id, payment_term_profile_id)\n', 'the draft columns');
  v_def := pg_temp.anchor_once(v_def,
    E'v_rev.buyer_reference, v_rev.purchase_order, v_rev.lines, v_q.id)\n',
    E'v_rev.buyer_reference, v_rev.purchase_order, v_rev.lines, v_q.id, v_rev.payment_term_profile_id)\n', 'the draft values');
  v_def := pg_temp.anchor_once(v_def,
    E'set service_date = p_service_date, due_on = p_due_on, revision = revision + 1\n',
    E'set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,\n'
    || E'           payment_term_profile_id = v_rev.payment_term_profile_id\n', 'the draft update');
  execute v_def;

  -- amend_customer_quote_v1 (0828): the new revision starts from the last one's profile
  v_def := pg_get_functiondef('public.amend_customer_quote_v1(uuid,uuid)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'purchase_order, notes, lines)\n',
    E'purchase_order, notes, lines, payment_term_profile_id)\n', 'the revision columns');
  v_def := pg_temp.anchor_once(v_def,
    E'v_last.notes, v_last.frozen -> ''lines_input'')\n',
    E'v_last.notes, v_last.frozen -> ''lines_input'', v_last.payment_term_profile_id)\n', 'the revision values');
  execute v_def;

  -- customer_quote_json (0828): each revision names its profile
  v_def := pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'''buyer_reference'', r.buyer_reference, ''purchase_order'', r.purchase_order, ''notes'', r.notes,\n',
    E'''buyer_reference'', r.buyer_reference, ''purchase_order'', r.purchase_order, ''notes'', r.notes,\n'
    || E'        ''payment_term_profile_id'', r.payment_term_profile_id,\n', 'the revision fields');
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1114);
