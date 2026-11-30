-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_reservation_outcome(p_status text, p_reservation_id uuid, p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_reservation_view(p_reservation_id) is null then
    raise exception 'the reservation could not be read back';
  end if;
  return public.mcp_outcome(p_status,
    coalesce(p_data, '{}'::jsonb) || public.mcp_reservation_view(p_reservation_id));
end;
$function$
