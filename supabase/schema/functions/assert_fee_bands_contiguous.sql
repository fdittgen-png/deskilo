-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assert_fee_bands_contiguous()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_expected int;
  r record;
begin
  v_ws := coalesce(new.workspace_id, old.workspace_id);
  -- a workspace may have zero bands only while it also has no members
  -- (freshly deleted); billing requires full coverage otherwise
  if not exists (select 1 from public.fee_bands where workspace_id = v_ws) then
    return null;
  end if;
  v_expected := 0;
  for r in select from_pct, to_pct from public.fee_bands
             where workspace_id = v_ws order by from_pct loop
    if r.from_pct <> v_expected then
      raise exception 'fee bands must be contiguous: expected a band starting at %, found %', v_expected, r.from_pct;
    end if;
    v_expected := r.to_pct;
  end loop;
  if v_expected <> 100 then
    raise exception 'fee bands must cover up to 100, last band ends at %', v_expected;
  end if;
  return null;
end;
$function$
