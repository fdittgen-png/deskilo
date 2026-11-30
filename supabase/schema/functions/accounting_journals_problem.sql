-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_journals_problem(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_role text;
  v_entry jsonb;
  v_codes text[] := '{}';
  v_code text;
  v_label text;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    return jsonb_build_object('problem', 'shape');
  end if;
  if p = '{}'::jsonb then return null; end if;
  if (select array_agg(k order by k) from jsonb_object_keys(p) k)
     <> array['bank', 'misc', 'purchases', 'sales'] then
    return jsonb_build_object('problem', 'shape');
  end if;
  foreach v_role in array array['sales', 'bank', 'purchases', 'misc'] loop
    v_entry := p -> v_role;
    if jsonb_typeof(v_entry) <> 'object'
       or jsonb_typeof(v_entry -> 'code') is distinct from 'string'
       or jsonb_typeof(v_entry -> 'label') is distinct from 'string' then
      return jsonb_build_object('problem', 'shape', 'role', v_role);
    end if;
    v_code := v_entry ->> 'code';
    v_label := v_entry ->> 'label';
    if btrim(v_code) = '' then
      return jsonb_build_object('problem', 'code', 'role', v_role);
    end if;
    if btrim(v_label) = '' then
      return jsonb_build_object('problem', 'label', 'role', v_role);
    end if;
    if v_code ~ '[[:cntrl:]|]' or v_label ~ '[[:cntrl:]|]' then
      return jsonb_build_object('problem', 'character', 'role', v_role);
    end if;
    if v_code = any(v_codes) then
      return jsonb_build_object('problem', 'duplicate', 'role', v_role);
    end if;
    v_codes := v_codes || v_code;
  end loop;
  return null;
end;
$function$
