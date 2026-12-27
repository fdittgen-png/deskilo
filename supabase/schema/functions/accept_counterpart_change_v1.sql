-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accept_counterpart_change_v1(p_workspace_id uuid, p_change_id uuid, p_number integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_got record;
  c public.interworkspace_changes;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_got from public.interworkspace_asked(p_workspace_id, p_change_id, p_number);
  c := v_got.found_change;
  if c.state = 'applied' or c.answered_request_id = p_request_id
     or c.state = 'pending' and c.agreed_at is not null and exists (select 1 from public.customer_order_revisions r
          where r.order_id = (v_got.found_order).sales_order_id and r.status = 'draft') then
    return public.interworkspace_told(p_workspace_id, (v_got.found_order).id, c.id);
  end if;
  if c.state <> 'pending' then raise exception 'the change was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  perform public.interworkspace_open(p_workspace_id, v_got.found_order);
  return public.interworkspace_carry_out(p_workspace_id, v_got.found_order, c, v_got.me, p_request_id, false);
end;
$function$
