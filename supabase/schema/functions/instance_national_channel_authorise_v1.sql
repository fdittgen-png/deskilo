-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_national_channel_authorise_v1(p_workspace_id uuid, p_country text, p_vat_id text, p_legal_id text, p_connection text, p_reference text, p_authorised_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cc text := public.eu_country_code(p_country);
  v_channel text := public.national_channel_of(public.eu_country_code(p_country));
  v_issuer record;
  v_connection text;
  v_name text;
  v_row public.national_channel_authorisations;
begin
  perform public.instance_operator_require(true);
  if v_channel is null then
    perform public.refuse('DKI10', '{"reason": "channel_unknown"}'::jsonb, 'this country names no national channel');
  end if;
  select * into v_issuer from public.national_channel_issuers(p_workspace_id) i
   where i.country_code = v_cc and i.issuer = public.national_channel_issuer(p_vat_id, p_legal_id);
  if not found then
    perform public.refuse('DKI10', '{"reason": "issuer_unknown"}'::jsonb, 'this business does not issue under these tax numbers');
  end if;
  if v_issuer.issuer = public.national_channel_issuer('', '') then
    perform public.refuse('DKI10', '{"reason": "issuer_unnamed"}'::jsonb, 'the issuer states no tax number');
  end if;
  -- held until the record is written: credentials saved meanwhile wait, and then close it
  perform 1 from public.einvoice_credentials c where c.workspace_id = p_workspace_id for share;
  v_connection := public.national_channel_connection(p_workspace_id, v_channel);
  if v_connection is null then
    perform public.refuse('DKI10', '{"reason": "connection_missing"}'::jsonb, 'the business has no connection to this channel');
  end if;
  if v_connection is distinct from p_connection then
    perform public.refuse('DKI10', '{"reason": "connection_changed"}'::jsonb, 'the connection changed since it was read');
  end if;
  if char_length(btrim(coalesce(p_reference, ''))) not between 1 and 100 or p_reference ~ '[[:cntrl:]]' then
    perform public.refuse('DKI10', '{"reason": "reference"}'::jsonb, 'the reference is one line of 1 to 100 characters');
  end if;
  if p_authorised_on is null or p_authorised_on > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKI10', '{"reason": "day"}'::jsonb, 'the day of the authorisation is today or earlier');
  end if;
  select coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), '') into v_name
    from public.profiles p where p.id = auth.uid();
  insert into public.national_channel_authorisations
    (workspace_id, country_code, channel, issuer, issuer_name, vat_id, legal_id, connection, reference, authorised_on,
     recorded_by, recorded_by_name)
  values (p_workspace_id, v_cc, v_channel, v_issuer.issuer, v_issuer.name, v_issuer.vat_id, v_issuer.legal_id,
          v_connection, btrim(p_reference), p_authorised_on, auth.uid(), coalesce(v_name, ''))
  returning * into v_row;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'national_channel_authorised', 'instance:' || auth.uid(),
          jsonb_build_object('authorisation_id', v_row.id, 'workspace_id', p_workspace_id, 'country', v_cc,
                             'channel', v_channel));
  return jsonb_build_object('id', v_row.id, 'recorded_at', v_row.recorded_at);
end;
$function$
