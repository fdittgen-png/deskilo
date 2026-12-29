-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_take_over(p_id uuid, p_change_id uuid)
 RETURNS interworkspace_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.interworkspace_orders;
  v_change public.interworkspace_changes;
  v_side text;
  v_me uuid;
  v_told jsonb;
  v_weighed jsonb;
begin
  select * into v_row from public.interworkspace_orders o where o.id = p_id;
  if v_row.state = 'proposed' and p_change_id is null and v_row.origin <> 'quote' then
    v_side := case v_row.origin when 'purchase_order' then 'seller' else 'buyer' end;
  elsif v_row.state = 'linked' and p_change_id is not null then
    select * into v_change from public.interworkspace_changes c where c.id = p_change_id and c.state = 'pending' and c.agreed_at is null;
    v_side := case v_change.side when 'seller' then 'buyer' when 'buyer' then 'seller' end;
  end if;
  v_me := public.interworkspace_auto(v_row, v_side);
  if v_me is null then return v_row; end if;
  if v_change.kind = 'revise' then
    v_weighed := public.interworkspace_weigh(v_row, v_change.side, v_change.payload, public.interworkspace_limit_of(case v_side when 'seller' then v_row.billing_link_id else v_row.party_link_id end));
    update public.interworkspace_changes c set limits = nullif(v_weighed, '{}') where c.id = v_change.id;
    if v_weighed ? 'asks' then return v_row; end if;
  end if;
  begin
    if v_change.id is null then
      perform public.interworkspace_accept(v_row, v_me, v_row.version, md5(v_row.id::text || ':' || v_row.version || ':auto')::uuid, true);
    else
      if v_change.side = 'seller' and v_change.kind = 'cancel' then
        -- held first, so that a receipt or a bill that is being written is seen
        perform 1 from public.purchase_orders o where o.id = v_row.purchase_order_id for update;
        if exists (select 1 from public.purchase_order_lines l where l.order_id = v_row.purchase_order_id and l.received_quantity + l.rejected_quantity > 0)
           or exists (select 1 from public.purchase_documents d where d.purchase_order_id = v_row.purchase_order_id and d.kind = 'bill' and d.state in ('pending', 'approved')) then
          return v_row;
        end if;
      end if;
      perform public.interworkspace_open(case v_side when 'seller' then v_row.workspace_id else v_row.buyer_workspace_id end, v_row);
      v_told := public.interworkspace_carry_out(case v_side when 'seller' then v_row.workspace_id else v_row.buyer_workspace_id end, v_row, v_change, v_me,
        md5(v_change.id::text || ':auto')::uuid, true);
      if v_told ->> 'state' = 'refused' then
        raise exception 'the change is not taken over: %', v_told ->> 'refusal' using errcode = 'DKQ19';
      end if;
    end if;
  -- each code that ends in 000 stands for its whole class: a refusal of the business rules, a value or a state that does not fit,
  -- a missing right. Two transactions that meet (class 40) are not among them: the server settles those with the whole command.
  exception when sqlstate 'DK000' or plpgsql_error or data_exception or integrity_constraint_violation or object_not_in_prerequisite_state
      or insufficient_privilege then
    raise log 'linked order % waits for a person: % %', p_id, sqlstate, sqlerrm;
  end;
  select * into v_row from public.interworkspace_orders o where o.id = p_id;
  return v_row;
end;
$function$
