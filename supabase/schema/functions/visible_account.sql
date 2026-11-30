-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.visible_account(p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_fields text[];
begin
  perform public.mcp_require_native();
  if p_user_id is null then raise exception 'account unavailable'; end if;
  select coalesce(array_agg(f), '{}') into v_fields
    from unnest(array['identity', 'about', 'contact_channels', 'presence']) f
   where public.account_field_visible_to(p_user_id, f, auth.uid());
  return public.account_projection(p_user_id, v_fields)
    || jsonb_build_object('can_message',
         p_user_id <> auth.uid()
         and not public.account_blocked_between(auth.uid(), p_user_id)
         and (public.account_field_visible_to(p_user_id, 'reachability', auth.uid())
              or exists (select 1 from public.account_conversations c
                          where c.user_a = least(auth.uid(), p_user_id)
                            and c.user_b = greatest(auth.uid(), p_user_id)
                            and c.request_state = 'accepted')));
end;
$function$
