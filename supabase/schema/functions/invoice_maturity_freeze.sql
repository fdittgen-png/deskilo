-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_maturity_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_days int;
  v_member_profile uuid;
  v_profile public.payment_term_profiles;
  v_due date;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz
    from public.workspaces w where w.id = new.workspace_id;
  if new.source = 'standalone' and new.due_on is not null then
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id, new.due_on, 'document_term',
            greatest(new.due_on - (new.issued_at at time zone v_tz)::date, 0),
            'the due date confirmed on the standalone invoice draft');
    return new;
  end if;
  if public.feature_effective(new.workspace_id, 'paymentTermProfiles') then
    select m.payment_term_profile_id into v_member_profile from public.members m where m.id = new.member_id;
    select p.* into v_profile
      from public.payment_term_profiles p
     where p.workspace_id = new.workspace_id
       and (p.id = v_member_profile or v_member_profile is null and p.is_default);
    if v_profile.id is not null then
      v_due := public.payment_term_due_on((new.issued_at at time zone v_tz)::date, v_profile.due_days, v_profile.end_of_month);
      insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
      values (new.workspace_id, new.id, v_due, 'document_term', v_due - (new.issued_at at time zone v_tz)::date,
              format('the payment-term profile %s in force at issue', coalesce(nullif(v_profile.label, ''), v_profile.code)));
      return new;
    end if;
  end if;
  v_days := least(greatest((public.setting_value(new.workspace_id, 'dunning.first_after_days') #>> '{}')::int, 0), 365);
  if public.setting_origin(new.workspace_id, 'dunning.first_after_days') = 'workspace' then
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id,
            (new.issued_at at time zone v_tz)::date + v_days, 'document_term', v_days,
            format('the workspace payment term of %s days in force at issue', v_days));
  else
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id,
            (new.issued_at at time zone v_tz)::date + v_days, 'default_term', v_days,
            format('no payment term configured; the default of %s days needs review', v_days));
  end if;
  return new;
end $function$
