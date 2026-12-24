-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.write_account_audience_refs(p_user uuid, p_field text, p_audience text, p_refs text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_user is null or p_user is distinct from auth.uid() then
    raise exception 'not authenticated';
  end if;
  perform public.account_visibility_lock(p_user);
  if p_field in ('contact_channels', 'presence') and p_audience = 'signed_in' then
    raise exception 'this field never goes beyond your spaces';
  end if;
  if p_field = 'busy_times' and p_audience in ('my_spaces', 'signed_in') then
    perform public.refuse('DKG11', '{"field": "audience", "reason": "not_offered"}'::jsonb, 'this part opens to chosen spaces only');
  end if;
  insert into public.account_field_audience (user_id, field, audience)
  values (p_user, p_field, p_audience)
  on conflict (user_id, field) do update set audience = excluded.audience;
  delete from public.account_field_audience_spaces
   where user_id = p_user and field = p_field;
  if p_audience = 'chosen_spaces' then
    -- The stamp trigger (0566) maps a reference of this installation to its
    -- local id and refuses an unknown one; another installation's keeps none.
    insert into public.account_field_audience_spaces (user_id, field, workspace_network_id)
    select distinct p_user, p_field, r from unnest(p_refs) r where r is not null;
  end if;
  if p_field = 'reachability' then
    insert into public.account_contact_settings (user_id, available)
    values (p_user, p_audience = 'signed_in')
    on conflict (user_id) do update set available = excluded.available
     where public.account_contact_settings.available is distinct from excluded.available;
  end if;
end;
$function$
