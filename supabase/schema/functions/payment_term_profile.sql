-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_term_profile(p_workspace_id uuid, p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.payment_term_profiles;
begin
  if auth.uid() is not null and not public.is_member_of(p_workspace_id) then
    raise exception 'a payment-term profile belongs to its business' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if p_profile_id is null then
    select * into v from public.payment_term_profiles p where p.workspace_id = p_workspace_id and p.is_default;
  else
    select * into v from public.payment_term_profiles p where p.workspace_id = p_workspace_id and p.id = p_profile_id;
  end if;
  if v.id is null then
    return null;
  end if;
  return jsonb_build_object('id', v.id, 'code', v.code, 'label', v.label, 'built_in', v.built_in, 'is_default', v.is_default,
    'retired', v.retired_at is not null, 'due_days', v.due_days, 'end_of_month', v.end_of_month,
    'discount_percent', v.discount_percent, 'discount_days', v.discount_days, 'late_penalty_rate', v.late_penalty_rate,
    'recovery_indemnity_minor', v.recovery_indemnity_minor, 'clauses', v.clauses);
end;
$function$
