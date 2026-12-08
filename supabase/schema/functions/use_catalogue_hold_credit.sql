-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_hold_credit(p_credit member_credits, p_left integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_credit.workspace_id;
  return public.use_catalogue_put_holding(p_credit.workspace_id, p_credit.member_id,
    public.use_catalogue_credit_product(p_credit),
    jsonb_build_object('table', 'member_credits', 'id', p_credit.id::text),
    p_left,
    (p_credit.purchased_at at time zone v_tz)::date,
    case when p_credit.expires_at is null then null
         else greatest(public.use_catalogue_last_day(p_credit.expires_at, v_tz),
                       (p_credit.purchased_at at time zone v_tz)::date) end);
end
$function$
