-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_workspace_once(p_client_request_id uuid, p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text DEFAULT 'dev'::text, p_with_twin boolean DEFAULT true, p_feature_flags jsonb DEFAULT NULL::jsonb, p_template_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caller uuid := auth.uid();
  v_claimed int := 0;
  v_existing uuid;
  v_id uuid;
begin
  if v_caller is null then
    raise exception 'not authenticated';
  end if;
  if p_client_request_id is null then
    raise exception 'a replayable creation needs a request id';
  end if;

  -- Claim the key. Exactly one caller wins; the rest read the answer. The
  -- key is the caller's own by construction: it is half of the primary key.
  insert into public.workspace_creation_requests (created_by, client_request_id)
  values (v_caller, p_client_request_id)
  on conflict do nothing;
  get diagnostics v_claimed = row_count;

  if v_claimed = 0 then
    select created_workspace_id into v_existing
      from public.workspace_creation_requests
     where created_by = v_caller and client_request_id = p_client_request_id;
    if v_existing is null then
      -- Claimed and not finished: still running in another transaction.
      -- A failed attempt rolled its claim back, so it is never this.
      raise exception 'that workspace is already being created';
    end if;
    return v_existing;
  end if;

  v_id := public.create_workspace(
    p_name, p_country_code, p_currency_code, p_timezone,
    p_environment, p_with_twin, p_feature_flags);

  -- The first template belongs to the creation: if it cannot be applied,
  -- nothing was created. `apply_workspace_template` checks the caller owns
  -- the target — they own the row just inserted — and that the template
  -- is readable.
  if p_template_id is not null then
    -- until it stands, it takes the functions of the template as they are, and so does its test business
    perform set_config('deskilo.being_made', (select string_agg(w.id::text, ' ') from public.workspaces s join public.workspaces w
      on w.id = s.id or w.pair_id = s.pair_id where s.id = v_id), true);
    perform public.apply_workspace_template(v_id, p_template_id);
    -- 0284: the twin is the same space; it gets the same template.
    perform public.apply_workspace_template(t.id, p_template_id)
       from public.workspaces s join public.workspaces t
         on t.pair_id = s.pair_id and t.id <> s.id
      where s.id = v_id and s.pair_id is not null;
    perform set_config('deskilo.being_made', '', true);
    -- a template that names no rights of the administrators leaves those a new business starts with
    update public.workspaces w set role_permissions = w.role_permissions || public.new_business_rights()
      from public.workspaces s
     where s.id = v_id and (w.id = s.id or w.pair_id = s.pair_id) and not w.role_permissions ? 'admin';
  end if;
  -- 0284: created as a pair, it is shown as one.
  if p_with_twin then
    perform public.feature_flags_write(w.id, '{"environmentPairs": true}'::jsonb, null, '{"source": "creation"}'::jsonb)
      from public.workspaces w cross join public.workspaces s
     where s.id = v_id and s.pair_id is not null and w.pair_id = s.pair_id;
  end if;

  update public.workspace_creation_requests
     set created_workspace_id = v_id
   where created_by = v_caller and client_request_id = p_client_request_id;
  return v_id;
end;
$function$
