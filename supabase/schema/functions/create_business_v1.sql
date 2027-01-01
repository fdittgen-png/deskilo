-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_business_v1(p_client_request_id uuid, p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text, p_with_twin boolean, p_template_id uuid, p_flags jsonb, p_kind jsonb, p_setup jsonb, p_tax jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_request public.workspace_creation_requests;
  v_id uuid;
  v_ws uuid;
  v_kind jsonb;
  v_left_off text[] := '{}';
  v_regime text := p_tax ->> 'regime';
  v_brought public.workspace_setup_journeys;
  v_setup jsonb;
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'not authenticated');
  end if;
  if p_client_request_id is null then
    perform public.refuse('DKN02', '{"field": "request_id"}'::jsonb, 'a creation needs a request id');
  end if;
  if p_tax is not null and coalesce(v_regime, '') not in ('vat_registered', 'exempt', 'not_subject') then
    perform public.refuse('DKN02', '{"field": "vat_regime"}'::jsonb, 'a new business charges VAT, is exempt as a small one, or is outside it');
  end if;
  -- two of the same request at once: the second waits here, then reads what the first one made
  perform pg_advisory_xact_lock(hashtextextended('create_business:' || auth.uid() || ':' || p_client_request_id, 0));
  select * into v_request from public.workspace_creation_requests r
   where r.created_by = auth.uid() and r.client_request_id = p_client_request_id;
  if v_request.created_workspace_id is not null then
    return jsonb_build_object('workspace_id', v_request.created_workspace_id, 'replayed', true, 'left_off', to_jsonb(v_request.left_off));
  end if;

  -- the words of the configuration it starts from: in the language the creation was filled in
  perform set_config('deskilo.creation_language', coalesce(p_kind ->> 'language', ''), true);
  v_id := public.create_workspace_once(p_client_request_id, p_name, p_country_code, p_currency_code, p_timezone,
    coalesce(p_environment, 'dev'), coalesce(p_with_twin, false), p_flags, p_template_id);

  for v_ws in select w.id from public.workspaces s join public.workspaces w on w.id = s.id or w.pair_id = s.pair_id
               where s.id = v_id order by w.id <> v_id loop
    v_kind := public.apply_business_kind_v1(v_ws, p_client_request_id, p_kind ->> 'kind', coalesce(p_kind ->> 'more_kinds', ''),
      (p_kind ->> 'profile_version')::int, p_kind ->> 'profile_digest', coalesce(p_kind -> 'flags', '{}'::jsonb), null,
      nullif(p_kind ->> 'shop_type', ''));
    -- there the refusal is an answer, so that it can be recorded; here it takes the business with it
    if v_kind ->> 'kind_stage' = 'refused' then
      perform public.refuse('DKX11', jsonb_build_object('problem', v_kind ->> 'refusal'), 'the kind of business changed since it was read');
    end if;
    if v_ws = v_id then
      select coalesce(array_agg(k order by k), '{}') into v_left_off from jsonb_array_elements_text(v_kind -> 'left_off') k;
    end if;
    -- The three seeded fees are shares of a coworking space. Without places there is one fee for everybody, nothing until
    -- the owner says how much, unless a template brought its own: one that holds none, or whose fees are in another
    -- currency, did not. Written here because the money of the business may be off.
    if not public.feature_effective(v_ws, 'placeBooking') and not exists (
         select 1 from public.workspace_templates t join public.workspace_template_applications a on a.template_id = t.id and a.workspace_id = v_ws
          where t.id = p_template_id and 'tariffs' = any (a.entities)
            and jsonb_array_length(coalesce(t.configuration->'tables'->'fee_bands', '[]'::jsonb)) > 0
            and not a.result->'refused' @> '[{"entity": "tariffs", "code": "currency"}]'::jsonb) then
      delete from public.fee_bands b where b.workspace_id = v_ws;
      insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (v_ws, 0, 100, 0, 0);
    end if;
    if jsonb_typeof(p_setup) = 'object' then
      -- a template brings answers of its own: the ones sent are saved on top of them, from the version they have
      select j.* into v_brought from public.workspace_setup_journeys j where j.workspace_id = v_ws;
      v_setup := case when found then public.setup_over_template(p_setup, v_brought, p_tax is not null) else p_setup end;
      perform public.setup_journey_write(v_ws, v_setup -> 'answers', coalesce(v_setup -> 'levels', '{}'::jsonb), v_brought.version, p_client_request_id,
        v_setup -> 'answer_sources', v_setup -> 'level_sources',
        (select coalesce(array_agg(q), '{}') from jsonb_array_elements_text(coalesce(v_setup -> 'undecided', '[]'::jsonb)) q),
        (v_setup ->> 'catalogue_version')::int);
    end if;
    if p_tax is not null then
      update public.workspaces w set vat_regime = v_regime, vat_regime_confirmed_at = now() where w.id = v_ws;
      if v_regime = 'vat_registered' then
        perform set_config('deskilo.first_vat_rates', v_ws::text, true);
        perform public.set_vat_rates(v_ws, p_tax -> 'rates');
        perform set_config('deskilo.first_vat_rates', '', true);
      end if;
    end if;
  end loop;

  update public.workspace_creation_requests r set left_off = v_left_off
   where r.created_by = auth.uid() and r.client_request_id = p_client_request_id;
  return jsonb_build_object('workspace_id', v_id, 'replayed', false, 'left_off', to_jsonb(v_left_off));
end;
$function$
