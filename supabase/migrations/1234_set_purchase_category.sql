-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new command; purchase_detail_v1 answers one key more, which an app of the last release does not read: it keeps
--  reading the category id from the purchase row and changes a draft's category through the draft save, as before)
--
-- The expense category of a draft supplier bill changes on its own. The app changed it by sending the whole draft
-- again through save_purchase_draft_v1, which rewrites every field of the document from what it is sent; the detail
-- the app sends back from does not carry everything a draft can hold (the service dates, the payer, a line's supply),
-- so a category change could reset what another door saved.
--
--   * set_purchase_category_v1(workspace, document, category, revision, request id) changes category_id (and the
--     category label kept beside it) of a draft bill and nothing else. It asks what the draft save asks of a bill: an
--     active member with managePurchases (DKN01), purchases on (0A000), the revision read. The category is resolved as at every door
--     (expense_category_resolve): one of the business's own and active, or the retired one the draft already holds;
--     none files the draft under none. It answers the new revision, the category id and its label. A bill that is no
--     longer a draft is DKD01, a stale revision DK409 with the revision held, a category not the business's DKX01; an
--     unknown document or one that is not a bill is DKN01. The request id replays its answer (purchase_request_begin/_end).
--   * purchase_detail_v1 names the category id, so the detail is read in one call (anchored patch of its answer).
-- A refusal carries a DK code the app already reads (DKN01, DKD01, DK409, DKG30, DKX01); no new code.

create or replace function public.set_purchase_category_v1(
  p_workspace_id uuid, p_document_id uuid, p_category_id uuid, p_revision integer, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_doc public.purchase_documents;
  v_cat_id uuid;
  v_cat_text text;
  v_result jsonb;
begin
  -- the draft save's right for a bill: an active member who captures supplier bills (no session finds no member)
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'only whoever captures supplier bills changes a bill''s category' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'purchases are switched off in this space' using errcode = '0A000';
  end if;
  -- the request is what was asked: the document, the category (none written '-', so clearing it is a request of its
  -- own) and the revision read. The same id with any of them different is refused (DKG30), never answered.
  v_digest := md5(auth.uid()::text || p_document_id::text || coalesce(p_category_id::text, '-')
                  || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'set_category', v_digest);
  if v_done is not null then return v_done; end if;

  -- locked: a draft save of the same bill waits, then meets the revision this one wrote
  select * into v_doc from public.purchase_documents
   where id = p_document_id and workspace_id = p_workspace_id for update;
  -- a member's receipt is the member's own document: its category changes through its own save, which checks the
  -- submitter, never through the bills right this command checks. An unknown id answers the same, so the refusal
  -- tells nothing of what another business holds.
  if v_doc.id is null or v_doc.kind <> 'bill' then
    raise exception 'only a supplier bill of this space changes its category here' using errcode = 'DKN01';
  end if;
  -- an approved bill is booked under its category; a pending one waits for a decision on what was sent
  if v_doc.state <> 'draft' then
    perform public.refuse('DKD01', jsonb_build_object('state', v_doc.state), 'only a draft can be edited');
  end if;
  if v_doc.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', v_doc.revision)::text;
  end if;
  if p_category_id is not null then
    -- the draft keeps a category retired since (it is held); a new pick is an active one of this business
    select r.category_id, r.snapshot into v_cat_id, v_cat_text
      from public.expense_category_resolve(p_workspace_id, p_category_id, null, v_doc.category_id) r;
  end if;
  -- the label goes with the id, as the draft save writes it: every reader of the text reads the category held
  update public.purchase_documents set
      revision = revision + 1,
      category = coalesce(v_cat_text, ''),
      category_id = v_cat_id
    where id = v_doc.id
    returning * into v_doc;
  v_result := jsonb_build_object('purchase_id', v_doc.id, 'revision', v_doc.revision,
                                 'category_id', v_doc.category_id, 'category', v_doc.category);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'set_category', v_digest, v_result);
end;
$fn$;
revoke execute on function public.set_purchase_category_v1(uuid, uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.set_purchase_category_v1(uuid, uuid, uuid, integer, uuid) to authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- purchase_detail_v1: the answer names the category id beside its label. Patched at one line of its answer, not
-- restated: a restatement would carry the whole body for one key and drop a later patch without a word.
do $migration$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.purchase_detail_v1(uuid, uuid)'::regprocedure),
    $o$    'category', d.category, 'currency', d.currency,
$o$,
    $n$    'category', d.category, 'category_id', d.category_id, 'currency', d.currency,
$n$);
  if v_def is null then raise exception '1234: purchase_detail_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end;
$migration$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1234);
