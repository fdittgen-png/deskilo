-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_purchase_category_v1(p_workspace_id uuid, p_document_id uuid, p_category_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_doc public.purchase_documents;
  v_cat_id uuid;
  v_cat_text text;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'purchases are switched off in this space';
  end if;
  -- the request is what was asked: the document, the category (none written '-', so clearing it is a request of its
  -- own) and the revision read. The same id with any of them different is refused (DKG30), never answered.
  v_digest := md5(auth.uid()::text || p_document_id::text || coalesce(p_category_id::text, '-')
                  || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'set_category', v_digest);
  if v_done is not null then return v_done; end if;

  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'not allowed to capture supplier bills';
  end if;
  -- locked: a draft save of the same bill waits, then meets the revision this one wrote
  select * into v_doc from public.purchase_documents
   where id = p_document_id and workspace_id = p_workspace_id for update;
  if v_doc.id is null then raise exception 'unknown purchase'; end if;
  -- a member's receipt is the member's own document: its category changes through its own save, which checks the
  -- submitter; this command checks only the bills right
  if v_doc.kind <> 'bill' then
    raise exception 'only a supplier bill changes its category here' using errcode = '22023';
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
$function$
