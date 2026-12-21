-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'an order header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  -- A key sent as JSON null is let through: the save reads it as the removal of that key.
  for v_key in select jsonb_object_keys(p_header) loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return p_header;
end;
$function$
