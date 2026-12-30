-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_assess(p_workspace_id uuid, p_issuer_site_id uuid, p_classes text[], p_document_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_country text;
  v_site public.sites;
  v_today date;
  v_month int;
  v_day int;
  v_assumed boolean := false;
  v_start date;
  v_year_end date;
  v_class text;
  v_on date;
  v_seen uuid[];
  v_found boolean;
  v_dated boolean;
  v_row record;
  v_base date;
  v_until date;
  v_latest date;
  v_unknown boolean := false;
  v_reasons text[] := '{}';
  v_rules jsonb := '[]'::jsonb;
  v_holds jsonb;
  v_us int;
begin
  select w.timezone, w.country_code into v_tz, v_country from public.workspaces w where w.id = p_workspace_id;
  if not found then raise exception 'no such workspace' using errcode = '22023'; end if;
  v_today := (public.business_now(p_workspace_id) at time zone coalesce(v_tz, 'UTC'))::date;
  if p_issuer_site_id is null then
    v_site := public.default_site(p_workspace_id);
  else
    select s.* into v_site from public.sites s
     where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id;
    if v_site.id is null then v_reasons := array_append(v_reasons, 'wrong_issuer'); end if;
  end if;
  v_country := upper(btrim(coalesce(nullif(btrim(v_site.country_code), ''), v_country, '')));

  if p_document_date is null then
    v_reasons := array_append(v_reasons, 'missing_trigger');
  else
    -- The end of the issuer's fiscal year the document falls in; the
    -- calendar year, flagged, where the issuer keeps no book profile.
    select b.fiscal_year_start_month, b.fiscal_year_start_day into v_month, v_day
      from public.book_profiles b
     where b.workspace_id = p_workspace_id and b.issuer_site_id = v_site.id
       and b.effective_from <= p_document_date
     order by b.effective_from desc limit 1;
    if v_month is null then
      v_assumed := true;
      v_month := 1;
      v_day := 1;
    end if;
    v_start := make_date(extract(year from p_document_date)::int, v_month, 1);
    v_start := least(v_start + (v_day - 1), (v_start + interval '1 month')::date - 1);
    if v_start > p_document_date then v_start := (v_start - interval '1 year')::date; end if;
    v_year_end := (v_start + interval '1 year')::date - 1;
  end if;

  foreach v_class in array coalesce(p_classes, '{}'::text[]) loop
    v_seen := '{}';
    v_found := false;
    -- The first pass reads the rule in force on the document's own date.
    v_dated := p_document_date is not null;
    foreach v_on in array array[coalesce(p_document_date, v_today), v_today] loop
      select t.id, t.country, t.valid_from, (t.value ->> 'years')::int as years, t.value ->> 'from' as start,
             t.source, t.confirmed
        into v_row
        from public.tax_reference t
       where t.domain = 'retention' and t.key = v_class
         and t.country in (v_country, '*')
         and t.valid_from <= v_on and (t.valid_to is null or t.valid_to > v_on)
       order by (t.country = '*'), t.valid_from desc
       limit 1;
      if not found and v_dated then
        -- No version was in force on the document's date: today's rule is
        -- read, but it is not the document's own.
        v_reasons := array_append(v_reasons, 'no_rule_on_date');
      end if;
      v_dated := false;
      if not found or v_row.id = any (v_seen) then continue; end if;
      v_seen := v_seen || v_row.id;
      v_found := true;
      v_base := case v_row.start when 'document_date' then p_document_date
                                 when 'fiscal_year_end' then v_year_end end;
      v_until := (v_base + make_interval(years => v_row.years))::date;
      if v_until is null then
        v_unknown := true;
        v_reasons := array_append(v_reasons, 'missing_trigger');
      else
        v_latest := greatest(v_latest, v_until);
      end if;
      if v_row.country = '*' then v_reasons := array_append(v_reasons, 'default_rule'); end if;
      if not v_row.confirmed then v_reasons := array_append(v_reasons, 'unconfirmed'); end if;
      if v_assumed and v_row.start = 'fiscal_year_end' then
        v_reasons := array_append(v_reasons, 'fiscal_calendar_assumed');
      end if;
      v_rules := v_rules || jsonb_build_array(jsonb_build_object(
        'class', v_class, 'country', v_row.country, 'years', v_row.years, 'from', v_row.start,
        'valid_from', v_row.valid_from, 'source', v_row.source, 'confirmed', v_row.confirmed,
        'until', v_until));
    end loop;
    if not v_found then
      v_unknown := true;
      v_reasons := array_append(v_reasons, 'no_rule');
    end if;
    -- A US space's own longer period is one more rule; it can only end later.
    if v_country = 'US' and p_document_date is not null then
      v_us := coalesce((public.setting_value(p_workspace_id, 'retention.us_years') #>> '{}')::int, 0);
      if v_us > 0 then
        v_until := (p_document_date + make_interval(years => v_us))::date;
        v_latest := greatest(v_latest, v_until);
        v_rules := v_rules || jsonb_build_array(jsonb_build_object(
          'class', v_class, 'country', 'US', 'years', v_us, 'from', 'document_date',
          'source', 'the space''s own setting retention.us_years', 'confirmed', true,
          'until', v_until));
      end if;
    end if;
  end loop;

  select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'issuer_site_id', h.issuer_site_id,
                                               'class', h.doc_class, 'reason', h.reason,
                                               'placed_at', h.placed_at)
                            order by h.placed_at), '[]'::jsonb)
    into v_holds
    from public.retention_holds h
   where h.workspace_id = p_workspace_id and h.released_at is null
     and (h.issuer_site_id is null or h.issuer_site_id = v_site.id)
     and (h.doc_class is null or h.doc_class = any (p_classes));

  return jsonb_build_object(
    'issuer_site_id', v_site.id,
    'country', v_country,
    'document_date', p_document_date,
    'rules', v_rules,
    'holds', v_holds,
    'retain_until', v_latest,
    'indefinite', jsonb_array_length(v_holds) > 0,
    'reasons', to_jsonb(array(select distinct r from unnest(v_reasons) r order by r)),
    'disposition', case
      when jsonb_array_length(v_holds) > 0 then 'retain'
      when v_latest > v_today then 'retain'
      when cardinality(v_reasons) > 0 or v_unknown then 'review_required'
      else 'eligible_for_erasure_review' end);
end;
$function$
