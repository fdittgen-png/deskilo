-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_terms_due(p_workspace_id uuid, p_member_id uuid, p_day date)
 RETURNS TABLE(due_on date, basis text, terms_days integer, evidence text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member_profile uuid;
  v_profile public.payment_term_profiles;
begin
  if public.feature_effective(p_workspace_id, 'paymentTermProfiles') then
    select m.payment_term_profile_id into v_member_profile from public.members m where m.id = p_member_id;
    select p.* into v_profile
      from public.payment_term_profiles p
     where p.workspace_id = p_workspace_id
       and (p.id = v_member_profile or v_member_profile is null and p.is_default);
    if v_profile.id is not null then
      due_on := public.payment_term_due_on(p_day, v_profile.due_days, v_profile.end_of_month);
      basis := 'document_term';
      terms_days := due_on - p_day;
      evidence := format('the payment-term profile %s in force at issue', coalesce(nullif(v_profile.label, ''), v_profile.code));
      return next;
      return;
    end if;
  end if;
  terms_days := least(greatest((public.setting_value(p_workspace_id, 'dunning.first_after_days') #>> '{}')::int, 0), 365);
  due_on := p_day + terms_days;
  if public.setting_origin(p_workspace_id, 'dunning.first_after_days') = 'workspace' then
    basis := 'document_term';
    evidence := format('the workspace payment term of %s days in force at issue', terms_days);
  else
    basis := 'default_term';
    evidence := format('no payment term configured; the default of %s days needs review', terms_days);
  end if;
  return next;
end
$function$
