-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_workspace(p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text DEFAULT 'dev'::text, p_with_twin boolean DEFAULT true, p_feature_flags jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws_id uuid;
  twin_id uuid;
  v_pair uuid;
  v_other text;
  -- who administers the business also reads its messages, books and opens its calendar; the owner changes it under Roles
  v_roles jsonb := jsonb_build_object('admin', to_jsonb(public.role_default_permissions('admin')
           || array['useMessages', 'makeReservations', 'viewCalendar']));
  -- Only an object is accepted. A client that sends an array or a
  -- string does not get to decide the shape of this column.
  v_flags jsonb := case
    when p_feature_flags is null then '{}'::jsonb
    when jsonb_typeof(p_feature_flags) = 'object' then p_feature_flags
    else '{}'::jsonb
  end;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if not public.user_has_email(auth.uid()) then raise exception 'an owner must have an e-mail address' using errcode = 'DKN02', detail = 'owner_email'; end if;
  if coalesce(p_environment, 'dev') not in ('dev', 'prod') then
    raise exception 'unknown environment %', p_environment using errcode = 'DKN02', detail = 'environment';
  end if;
  v_pair := case when p_with_twin then gen_random_uuid() else null end;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment,
     pair_id, role_permissions)
  values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
          auth.uid(), coalesce(p_environment, 'dev'), v_pair, v_roles)
  returning id into ws_id;
  if v_flags <> '{}'::jsonb then
    perform public.feature_flags_write(ws_id, v_flags, null, '{"source": "creation"}'::jsonb);
  end if;
  -- #5287: a currency withdrawn on or before the new workspace's own day is refused; the creation rolls back.
  perform public.refuse('DKR04', jsonb_build_object('currency', c.code, 'withdrawn_on', c.withdrawn_on),
      format('the currency %s was withdrawn on %s', c.code, c.withdrawn_on))
     from public.currency_reference c
    where c.code = upper(p_currency_code)
      and c.withdrawn_on <= public.workspace_today(ws_id);
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
  values (ws_id, auth.uid(), true, true, 'founder', 0);
  update public.members set member_number = public.next_document_number(ws_id, 'member')
    where workspace_id = ws_id and user_id = auth.uid();
  -- the site that stands for the business itself: its first document already has an issuer
  perform public.ensure_default_site(ws_id);
  if p_with_twin then
    v_other := case when coalesce(p_environment, 'dev') = 'dev' then 'prod' else 'dev' end;
    insert into public.workspaces
      (name, country_code, currency_code, timezone, created_by, environment,
       pair_id, role_permissions)
    values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
            auth.uid(), v_other, v_pair, v_roles)
    returning id into twin_id;
    if v_flags <> '{}'::jsonb then
      perform public.feature_flags_write(twin_id, v_flags, null, '{"source": "creation"}'::jsonb);
    end if;
    insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
    values (twin_id, auth.uid(), true, true, 'founder', 0);
    update public.members set member_number = public.next_document_number(twin_id, 'member')
      where workspace_id = twin_id and user_id = auth.uid();
    perform public.ensure_default_site(twin_id);
  end if;
  return ws_id;
end;
$function$
