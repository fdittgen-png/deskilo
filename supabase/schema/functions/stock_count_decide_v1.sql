-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_decide_v1(p_workspace_id uuid, p_request_id uuid, p_count_id uuid, p_decision text, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_can_approve boolean;
  v_peek public.stock_counts;
  v_c public.stock_counts;
  v_digest text;
  v_done jsonb;
  v_unit text;
  v_loss uuid;
  v_diff numeric;
  v_mid uuid;
  v_state text;
  v_part integer := 0;
  v_one uuid;
  t record;
  v_result jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to decide a count' using errcode = 'DKN01';
  end if;
  select * into v_me from public.members where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_me.id is null then raise exception 'not allowed to decide a count' using errcode = 'DKN01'; end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') or not public.feature_effective(p_workspace_id, 'stockCounts') then
    raise exception 'counts are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or p_count_id is null or p_decision is null or p_decision not in ('apply', 'reject', 'cancel')
     or char_length(coalesce(p_note, '')) > 300 then
    raise exception 'a decision has a request id, a count, apply, reject or cancel, and at most 300 characters of note' using errcode = 'DKG07';
  end if;
  v_can_approve := public.has_permission(p_workspace_id, 'approveStockAdjustments');
  select * into v_peek from public.stock_counts where workspace_id = p_workspace_id and count_id = p_count_id;
  -- the right first, without a lock
  if p_decision in ('apply', 'reject') and not v_can_approve then
    raise exception 'only someone who may approve adjustments decides a count' using errcode = 'DKN01';
  end if;
  if p_decision = 'cancel' and not (v_can_approve or (v_peek.id is not null and v_peek.author_member_id = v_me.id
                                                      and public.has_permission(p_workspace_id, 'manageStock'))) then
    raise exception 'a count is cancelled by its author or by someone who may approve adjustments' using errcode = 'DKN01';
  end if;
  if v_peek.id is null then raise exception 'not a count of this business' using errcode = 'DKG04'; end if;

  v_digest := md5(jsonb_build_array(p_count_id, p_decision, coalesce(p_note, ''))::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_count_decide', v_digest);
  if v_done is not null then return v_done; end if;

  perform 1 from public.services where id = v_peek.item_id and workspace_id = p_workspace_id for update;
  select * into v_c from public.stock_counts where id = v_peek.id for update;
  v_state := case p_decision when 'apply' then 'applied' when 'reject' then 'rejected' else 'cancelled' end;
  if v_c.state <> 'recorded' then
    -- the same decision sent again answers what it decided; another decision of a decided count is refused
    if v_c.state = v_state then
      return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_count_decide', v_digest, jsonb_build_object(
        'count_id', v_c.count_id, 'state', v_c.state, 'movement_id', v_c.applied_movement_id,
        'difference', (v_c.observed_quantity - v_c.baseline_quantity)::text));
    end if;
    raise exception 'this count was already decided' using errcode = 'DKG19';
  end if;

  v_mid := null;
  if p_decision = 'apply' then
    -- whoever counted does not approve their own count while someone else may: a business of one approves its own
    if v_c.author_member_id = v_me.id and exists (
         select 1 from public.members m
          where m.workspace_id = p_workspace_id and m.status = 'active' and m.id <> v_me.id
            and public.member_has_permission(m.id, 'approveStockAdjustments')) then
      raise exception 'a count is approved by someone other than whoever counted it, since there is someone' using errcode = 'DKG21';
    end if;
    -- the stock moved since it was counted: nothing is overwritten, a fresh count is reviewed
    if public.stock_scope_moves(p_workspace_id, v_c.item_id, v_c.variant_id, v_c.lot_id, v_c.location_id) <> v_c.baseline_moves then
      raise exception 'the stock moved since it was counted: count it again' using errcode = 'DKG20';
    end if;
    v_diff := v_c.observed_quantity - v_c.baseline_quantity;
    if v_diff <> 0 then
      select inventory_unit into v_unit from public.services where id = v_c.item_id;
      v_loss := public.stock_place(p_workspace_id, 'loss');
      v_mid := (public.stock_apply_lines(p_workspace_id, v_me.id, p_request_id, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          'item_id', v_c.item_id, 'lot_id', v_c.lot_id, 'variant_id', v_c.variant_id, 'quantity', abs(v_diff)::text, 'expired_ack', true,
          'from', case when v_diff > 0 then v_loss else v_c.location_id end,
          'to', case when v_diff > 0 then v_c.location_id else v_loss end))),
        'adjustment', public.business_now(p_workspace_id), '{}'::jsonb, 'count') -> 0 ->> 'id')::uuid;
    end if;
  end if;
  update public.stock_counts
     set state = v_state, decided_by_member_id = v_me.id, decided_at = public.business_now(p_workspace_id), decision_note = coalesce(p_note, ''),
         applied_movement_id = v_mid
   where id = v_c.id;
  v_result := jsonb_build_object('count_id', v_c.count_id, 'state', v_state, 'movement_id', v_mid,
    'difference', (v_c.observed_quantity - v_c.baseline_quantity)::text);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_count_decide', v_digest, v_result);
end;
$function$
