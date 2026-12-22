-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_states(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'country', i.country_code, 'channel', c.channel, 'name', i.name, 'vat_id', i.vat_id, 'legal_id', i.legal_id,
           'connection', n.connection,
           'tested', exists (select 1 from public.national_channel_acceptances a
                              where a.workspace_id = p_workspace_id and a.country_code = i.country_code
                                and a.channel = c.channel
                                and a.receipt ->> 'binding' = public.national_channel_binding(p_workspace_id, c.channel)),
           'state', case when r.connection = n.connection then 'authorised'
                         when public.national_channel_kept_open(p_workspace_id, i.country_code, i.issuer) then 'kept_open'
                         when r.id is not null then 'changed'
                         else 'waiting' end,
           'reference', r.reference, 'authorised_on', r.authorised_on,
           'recorded_by', r.recorded_by_name, 'recorded_at', r.recorded_at)
           order by i.country_code, i.name), '[]'::jsonb)
    from public.national_channel_issuers(p_workspace_id) i
    cross join lateral (select public.national_channel_of(i.country_code) as channel) c
    cross join lateral (select public.national_channel_connection(p_workspace_id, c.channel) as connection) n
    -- the record that holds now, else the newest: a second record for an older connection never hides it
    left join lateral (select * from public.national_channel_authorisations x
                        where x.workspace_id = p_workspace_id and x.country_code = i.country_code and x.issuer = i.issuer
                        order by (x.connection is not distinct from n.connection) desc, x.recorded_at desc limit 1) r on true
   where c.channel is not null
     and coalesce((public.issuing_gate_on(i.country_code, public.workspace_today(p_workspace_id))
                     ->> 'national_channel_required')::boolean, false)
$function$
