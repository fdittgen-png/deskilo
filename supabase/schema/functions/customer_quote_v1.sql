-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_v1(p_workspace_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_q public.customer_quotes;
begin
  if not public.customer_quotes_readable(p_workspace_id) then
    raise exception 'reading quotes needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_q from public.customer_quotes q where q.id = p_quote_id and q.workspace_id = p_workspace_id;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  return public.customer_quote_json(v_q);
end
$function$
