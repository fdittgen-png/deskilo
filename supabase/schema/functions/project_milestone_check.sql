-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_check(w uuid, data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 weight numeric := (data->>'weight')::numeric;
 amount numeric := (data->>'amount')::numeric;
 field text;
 wrong jsonb;
begin
 wrong:=case
  when data ? 'title' and coalesce(btrim(data->>'title'),'')='' then '{"field": "title", "reason": "missing"}'
  when length(btrim(data->>'title'))>180 then '{"field": "title", "reason": "too_long"}'
  when data ? 'weight' and weight is null then '{"field": "weight", "reason": "missing"}'
  when weight<=0 or weight='NaN' then '{"field": "weight", "reason": "not_positive"}'
  when weight>1000 then '{"field": "weight", "reason": "too_large"}'
  when weight<>trunc(weight) then '{"field": "weight", "reason": "precision", "digits": 0}'
  when amount<=0 or amount='NaN' then '{"field": "amount", "reason": "not_positive"}'
  when amount>9999999999 then '{"field": "amount", "reason": "too_large"}'
  when scale(trim_scale(amount))>digits then jsonb_build_object('field','amount','reason','precision','digits',digits) end;
 foreach field in array array['accepted_by','accepted_reference'] loop
  if wrong is null and length(btrim(data->>field))>180 then wrong:=jsonb_build_object('field',field,'reason','too_long'); end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $function$
