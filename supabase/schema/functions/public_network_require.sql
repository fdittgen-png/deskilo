-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_network_require(p_operation text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_claim text;
  v_op text;
  v_version int;
  v_entry jsonb;
begin
  v_claim := nullif(current_setting('request.headers', true), '')::jsonb ->> 'x-deskilo-operation';
  select e into v_entry
    from jsonb_array_elements(public.public_network_descriptor() -> 'operations') e
   where e ->> 'id' = p_operation;
  if v_entry is null then
    raise exception 'unsupported public network version';
  end if;
  if v_claim is null then
    v_op := p_operation;
    v_version := (v_entry ->> 'unlabelled')::int;
  elsif v_claim ~ '^[a-z]+(\.[a-z_]+)+@[0-9]{1,4}$' then
    v_op := split_part(v_claim, '@', 1);
    v_version := split_part(v_claim, '@', 2)::int;
  else
    raise exception 'unsupported public network version';
  end if;
  if v_op <> p_operation or v_version is null
     or not (v_entry -> 'versions') @> to_jsonb(v_version) then
    raise exception 'unsupported public network version';
  end if;
end;
$function$
