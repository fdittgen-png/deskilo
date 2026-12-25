-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.link_purchase_source_v1(p_workspace_id uuid, p_purchase_id uuid, p_source_kind text, p_source_id uuid, p_revision integer, p_request_id uuid)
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
  v_inbox public.einvoice_inbox;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'not allowed to link purchase sources';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'purchases are switched off in this space';
  end if;
  v_digest := md5(auth.uid()::text || p_purchase_id::text || p_source_kind || p_source_id::text
                  || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'link', v_digest);
  if v_done is not null then return v_done; end if;

  select * into v_doc from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if v_doc.id is null then raise exception 'unknown purchase'; end if;
  if v_doc.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if v_doc.state in ('rejected', 'cancelled') then
    raise exception 'a rejected or cancelled purchase takes no new evidence';
  end if;
  if p_source_kind <> 'inbox' then
    raise exception 'only a received supplier invoice can be linked by hand';
  end if;
  select * into v_inbox from public.einvoice_inbox
   where id = p_source_id and workspace_id = p_workspace_id for update;
  if v_inbox.id is null then raise exception 'unknown supplier invoice'; end if;
  if v_inbox.status = 'rejected' then raise exception 'that supplier invoice was rejected'; end if;
  if v_inbox.currency <> v_doc.currency then
    raise exception 'the invoice is in another currency than the purchase';
  end if;
  if v_doc.supplier_id is not null and v_inbox.supplier_id is not null
     and v_doc.supplier_id <> v_inbox.supplier_id then
    raise exception 'the invoice belongs to another supplier';
  end if;
  -- One economic acquisition once: an invoice that already funds an expense
  -- links only to the purchase of THAT expense.
  if v_inbox.matched_event_id is not null and not exists (
       select 1 from public.purchase_sources s
        where s.purchase_id = v_doc.id and s.source_kind = 'expense_event'
          and s.source_id = v_inbox.matched_event_id) then
    raise exception 'that invoice already funds another expense';
  end if;
  if exists (select 1 from public.purchase_sources s
              where s.workspace_id = p_workspace_id and s.source_kind = 'inbox'
                and s.source_id = v_inbox.id and s.purchase_id <> v_doc.id) then
    raise exception 'that invoice is already linked to another purchase';
  end if;
  insert into public.purchase_sources
    (workspace_id, purchase_id, source_kind, source_id, role, original_hash,
     original_reference, linked_by)
  values (p_workspace_id, v_doc.id, 'inbox', v_inbox.id, 'evidence', coalesce(v_inbox.document_hash, ''),
          left(v_inbox.invoice_number, 200), v_me)
  on conflict (workspace_id, source_kind, source_id) do nothing;
  v_result := jsonb_build_object('purchase_id', v_doc.id, 'source_kind', 'inbox',
                                 'source_id', v_inbox.id);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'link', v_digest, v_result);
end;
$function$
