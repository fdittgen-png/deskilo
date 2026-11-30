-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_my_account(p_as text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_seen text[];
  v_fields text[];
begin
  perform public.mcp_require_native();
  if p_as is null or p_as not in ('my_spaces', 'signed_in', 'nobody') then
    raise exception 'unknown audience';
  end if;
  v_seen := case p_as
    when 'signed_in' then array['signed_in']
    when 'my_spaces' then array['my_spaces', 'chosen_spaces', 'signed_in']
    else array['nobody', 'my_spaces', 'chosen_spaces', 'signed_in'] end;
  select coalesce(array_agg(f), '{}') into v_fields
    from unnest(array['identity', 'about', 'contact_channels', 'presence']) f
   where public.account_audience_of(v_me, f) = any(v_seen);
  return public.account_projection(v_me, v_fields)
    || jsonb_build_object('can_message',
         p_as <> 'nobody'
         and public.account_audience_of(v_me, 'reachability') = any(v_seen));
end;
$function$
