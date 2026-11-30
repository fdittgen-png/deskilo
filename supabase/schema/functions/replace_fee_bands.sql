-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.replace_fee_bands(p_workspace_id uuid, p_bands jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_expected int := 0;
  b record;
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only the owner may edit fee bands';
  end if;
  if not public.feature_effective(p_workspace_id, 'moneyTab') then
    raise exception 'money is switched off in this space' using errcode = '55000';
  end if;
  if p_bands is null or jsonb_typeof(p_bands) <> 'array' or jsonb_array_length(p_bands) = 0 then
    raise exception 'at least one band is required';
  end if;
  for b in
    select (x->>'from_pct')::int as from_pct, (x->>'to_pct')::int as to_pct,
           (x->>'fee_cents')::int as fee_cents,
           (x->>'overage_fee_cents')::int as overage_fee_cents
    from jsonb_array_elements(p_bands) x
    order by (x->>'from_pct')::int
  loop
    if b.from_pct <> v_expected then
      raise exception 'bands must be contiguous from 0 to 100 (gap or overlap at %)', b.from_pct;
    end if;
    if b.fee_cents < 0 or b.overage_fee_cents < 0 then
      raise exception 'fees must be >= 0';
    end if;
    v_expected := b.to_pct;
  end loop;
  if v_expected <> 100 then
    raise exception 'bands must cover up to 100 (last band ends at %)', v_expected;
  end if;

  delete from public.fee_bands where workspace_id = p_workspace_id;
  insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
  select p_workspace_id, (x->>'from_pct')::int, (x->>'to_pct')::int,
         coalesce((x->>'fee_cents')::int, 0), coalesce((x->>'overage_fee_cents')::int, 0)
  from jsonb_array_elements(p_bands) x;
end;
$function$
