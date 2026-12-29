-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_counterpart_limit_v1(p_workspace_id uuid, p_link_id uuid, p_percent numeric, p_cents bigint, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_percent <> round(p_percent, 1) or p_percent not between 0 and 100 then
    raise exception 'a percent is between 0 and 100 with one decimal' using errcode = 'DKQ06', detail = 'percent';
  end if;
  if p_cents not between 0 and 100000000000 then raise exception 'an amount is not below zero' using errcode = 'DKQ06', detail = 'cents'; end if;
  if public.interworkspace_limit_link(p_workspace_id, p_link_id, p_request_id, true) = 'seller' then
    update public.billing_party_links l set auto_limit_percent = p_percent, auto_limit_cents = p_cents, auto_limit_notice = false where l.id = p_link_id;
  else
    update public.party_links l set auto_limit_percent = p_percent, auto_limit_cents = p_cents, auto_limit_notice = false where l.id = p_link_id;
  end if;
  return public.interworkspace_limit_at(p_link_id);
end;
$function$
