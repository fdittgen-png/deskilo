-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_provenance_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_day date;
  v_rows int;
  v_digest text;
  v_rule jsonb := '{"status": "unknown"}'::jsonb;
  v_snapshot_sha text;
begin
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id;
  v_day := public.book_local_day(new.workspace_id, coalesce(new.issued_at, public.business_now(new.workspace_id)));
  select count(*), encode(sha256(convert_to(coalesce(string_agg(r.domain || '|' || r.country || '|' || r.key || '|' || r.valid_from::text,
                                                                ';' order by r.domain, r.country, r.key, r.valid_from), ''), 'utf8')), 'hex')
    into v_rows, v_digest
    from public.tax_reference r
   where (r.country = v_country or r.country = '*')
     and r.valid_from <= v_day and (r.valid_to is null or r.valid_to >= v_day);
  if v_rows > 0 then
    v_rule := jsonb_build_object('status', 'known', 'as_of', v_day, 'country', v_country,
                                 'rows', v_rows, 'digest', v_digest);
  end if;
  if new.legal_snapshot is not null then
    v_snapshot_sha := encode(sha256(convert_to(new.legal_snapshot::text, 'utf8')), 'hex');
  end if;
  perform public.record_provenance(new.workspace_id, 'invoice', new.id,
    jsonb_build_object('issuer_member_id', new.issuer_member_id, 'country_code', v_country,
                       'currency', new.currency, 'kind', new.kind),
    '{}'::jsonb,
    jsonb_build_object('legal_snapshot_sha256', v_snapshot_sha,
                       'qrr_frozen', coalesce(new.legal_snapshot ->> 'qrr', '') <> ''),
    v_rule);
  return null;
end;
$function$
