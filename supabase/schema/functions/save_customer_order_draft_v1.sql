-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb, p_header jsonb DEFAULT NULL::jsonb, p_one_time_party jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid := (public.customer_order_actor(p_workspace_id)).id;
  -- an order with a customer made for it is kept by that customer, under the same id
  v_kept boolean := p_request_id is not null and p_order_id is null and nullif(p_one_time_party, 'null'::jsonb) is null;
  v_answer jsonb;
begin
  if v_kept then
    v_answer := public.command_request_begin(p_workspace_id, p_request_id, 'customer_order_draft',
      md5(jsonb_build_array(auth.uid(), p_subject, p_ordered_on, p_requested_on, p_buyer_reference, p_notes, p_lines, p_header)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  v_answer := public.save_customer_order_draft_core(p_workspace_id, v_actor, p_order_id, p_expected_version, p_subject,
    p_ordered_on, p_requested_on, p_buyer_reference, p_notes, p_lines, p_header, p_one_time_party, p_request_id);
  if v_kept then perform public.command_request_end(p_workspace_id, p_request_id, v_answer); end if;
  return v_answer;
end;
$function$
