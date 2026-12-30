-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charges_without_bill_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues bills reads what stands on none' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object('charge_id', c.charge_id, 'member_id', c.member_id,
             'member', coalesce(nullif(public.billing_party_display_name(c.member_id), ''),
                                (select public.session_person_name(m) from public.members m where m.id = c.member_id), ''),
             'day', c.day, 'what', c.what, 'amount_cents', c.amount_cents,
             'period', c.period, 'to_period', c.to_period, 'state', c.state) order by c.day, c.charge_id)
      from public.charges_without_bill(p_workspace_id) c), '[]'::jsonb));
end
$function$
