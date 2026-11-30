-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_set_payment_instructions(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id',
    'iban', 'bic', 'bank_name', 'account_number', 'bank_code', 'qr_iban']);
  -- The Payment methods screen sits behind the money functionality: with it
  -- off nobody is asked (42501 is what the confirmation maps to not_exposed).
  if not public.feature_effective(p_workspace_id, 'moneyTab') then
    raise exception 'money is switched off in this space' using errcode = '42501';
  end if;
  v := public.payment_instructions_plan(p_workspace_id, p_args);
  if v->'changes' = '[]'::jsonb then
    raise exception 'the bank account changes nothing' using errcode = '22023';
  end if;
  return jsonb_build_object('kind', 'payment_instructions', 'changes', v->'changes', 'revision', v->>'revision');
end;
$function$
