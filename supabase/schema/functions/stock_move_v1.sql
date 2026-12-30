-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_move_v1(p_workspace_id uuid, p_request_id uuid, p_lines jsonb, p_reason text, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_links jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_at timestamptz := coalesce(p_occurred_at, public.business_now(p_workspace_id));
  v_links jsonb := coalesce(p_links, '{}'::jsonb);
  v_out jsonb;
begin
  -- a delegated (assistant) session never moves stock, as the typed commands refuse it
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to move stock' using errcode = 'DKN01';
  end if;
  select id into v_me from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'manageStock') then
    raise exception 'not allowed to move stock' using errcode = 'DKN01';
  end if;
  -- stock made from nothing, with no document behind it, is approved: by whoever holds the right to approve
  -- adjustments, however it is made (an adjustment, or an opening count)
  if p_reason in ('adjustment', 'opening') and not public.has_permission(p_workspace_id, 'approveStockAdjustments') then
    raise exception 'an adjustment or an opening is made by someone who may approve adjustments' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'stock management is off' using errcode = 'DKG01';
  end if;
  if p_request_id is null
     or not exists (select 1 from public.stock_reasons where key = p_reason)
     or coalesce(jsonb_typeof(p_lines), '') <> 'array'
     or jsonb_array_length(p_lines) not between 1 and 200
     or jsonb_typeof(v_links) <> 'object'
     or v_at > public.business_now(p_workspace_id) + interval '5 minutes' then
    raise exception 'a move has a request id, a known reason, a past time and 1 to 200 lines'
      using errcode = 'DKG07';
  end if;
  if (v_links ? 'receipt_line_id' and not exists (select 1 from public.purchase_order_receipt_lines x
        where x.id = nullif(v_links ->> 'receipt_line_id', '')::uuid and x.workspace_id = p_workspace_id))
     or (v_links ? 'purchase_line_id' and not exists (select 1 from public.purchase_lines x
        where x.id = nullif(v_links ->> 'purchase_line_id', '')::uuid and x.workspace_id = p_workspace_id))
     or (v_links ? 'event_id' and not exists (select 1 from public.events x
        where x.id = nullif(v_links ->> 'event_id', '')::uuid and x.workspace_id = p_workspace_id))
     or (v_links ? 'invoice_id' and not exists (select 1 from public.invoices x
        where x.id = nullif(v_links ->> 'invoice_id', '')::uuid and x.workspace_id = p_workspace_id)) then
    raise exception 'a link names a record of another business or none' using errcode = 'DKG07';
  end if;
  v_digest := md5(p_reason || '|' || coalesce(p_occurred_at::text, '') || '|' || p_lines::text || '|' || v_links::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_move', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  v_out := public.stock_apply_lines(p_workspace_id, v_me, p_request_id, p_lines, p_reason, v_at, v_links, 'generic');
  v_out := public.request_finish(p_workspace_id, p_request_id, 'stock_move', v_digest,
                                 jsonb_build_object('request_id', p_request_id, 'movements', v_out));
  return v_out;
end;
$function$
