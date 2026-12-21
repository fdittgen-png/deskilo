-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_customer_payment_method_v1(p_workspace uuid, p_subject uuid, p_method text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_method text := nullif(p_method, '');
begin
  perform public.billing_manage_guard(p_workspace);
  if public.feature_effective(p_workspace, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
  if not public.billing_customer_ok(p_workspace, p_subject) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if v_method is not null and not (v_method = any (public.payment_method_ids())) then
    raise exception 'a customer pays by a method of the list' using errcode = 'DKQ06', detail = 'payment_method';
  end if;
  update public.members set default_payment_method = v_method
   where id = p_subject and workspace_id = p_workspace;
  return jsonb_build_object('subject_id', p_subject, 'payment_method', v_method);
end;
$function$
