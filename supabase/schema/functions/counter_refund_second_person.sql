-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_refund_second_person(p_workspace_id uuid, p_member_id uuid, p_correction counter_receipts, p_request_id uuid, p_amount_minor bigint, p_approval_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(public.setting_value(p_workspace_id, 'counter.refund_second_person') #>> '{}', 'off') = 'off' then
    return '{}'::jsonb;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('counter-refund-sale:' || coalesce(p_correction.corrects_receipt_id, p_correction.id)::text, 0));
  return public.counter_second_person(p_workspace_id, p_member_id, 'refund', p_correction.id, p_request_id, p_amount_minor,
    public.counter_sale_given_back(p_correction) + p_amount_minor, p_approval_id);
end;
$function$
