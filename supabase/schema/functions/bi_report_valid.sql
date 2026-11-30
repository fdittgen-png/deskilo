-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_report_valid(p jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_page jsonb;
  v_vis jsonb;
  v_ids text[] := '{}';
  v_orders int[];
  v_visuals int := 0;
  v_period jsonb;
  v_style jsonb;
  v_type text;
  v_above jsonb;
begin
  v_period := p -> 'period';
  v_style := coalesce(p -> 'printStyle', 'null'::jsonb);
  if not coalesce(
       jsonb_typeof(p) = 'object'
       and octet_length(p::text) <= 65536
       and p -> 'v' = '2'::jsonb
       and not exists (select 1 from jsonb_object_keys(p) k
                        where k not in ('v', 'reportFilters', 'period', 'pages', 'printStyle'))
       and public.bi_report_filters_valid(p -> 'reportFilters')
       and jsonb_typeof(p -> 'pages') = 'array'
       and jsonb_array_length(p -> 'pages') between 1 and 4
       and jsonb_typeof(v_period) = 'object'
       and (v_period ->> 'grain') in ('month', 'quarter', 'year')
       and (
         (v_period ->> 'mode' = 'relative'
          and not exists (select 1 from jsonb_object_keys(v_period) k
                           where k not in ('mode', 'grain', 'offset'))
          and jsonb_typeof(v_period -> 'offset') = 'number'
          and (v_period ->> 'offset') ~ '^-?[0-9]{1,3}$')
         or
         (v_period ->> 'mode' = 'fixed'
          and not exists (select 1 from jsonb_object_keys(v_period) k
                           where k not in ('mode', 'grain', 'at'))
          and jsonb_typeof(v_period -> 'at') = 'string'
          and (v_period ->> 'at') ~ case v_period ->> 'grain'
                when 'month' then '^2[0-9]{3}-(0[1-9]|1[0-2])$'
                when 'quarter' then '^2[0-9]{3}-Q[1-4]$'
                else '^2[0-9]{3}$' end))
       and (v_style = 'null'::jsonb or (
         jsonb_typeof(v_style) = 'object'
         and not exists (select 1 from jsonb_object_keys(v_style) k
                          where k not in ('paper', 'orientation', 'showSources', 'margin',
                                          'header', 'footer', 'pageBreaks'))
         and coalesce(v_style ->> 'paper', 'A4') in ('A4', 'Letter')
         and coalesce(v_style ->> 'orientation', 'portrait') in ('portrait', 'landscape')
         and coalesce(jsonb_typeof(v_style -> 'showSources'), 'boolean') = 'boolean'
         and coalesce(v_style ->> 'margin', 'normal') in ('narrow', 'normal', 'wide')
         -- a typed line: plain text on one line, at most 120 characters
         and coalesce(jsonb_typeof(v_style -> 'header'), 'string') = 'string'
         and char_length(coalesce(v_style ->> 'header', '')) <= 120
         and coalesce(v_style ->> 'header', '') !~ '[\x01-\x1f\x7f]'
         and coalesce(jsonb_typeof(v_style -> 'footer'), 'string') = 'string'
         and char_length(coalesce(v_style ->> 'footer', '')) <= 120
         and coalesce(v_style ->> 'footer', '') !~ '[\x01-\x1f\x7f]'
         and coalesce(jsonb_typeof(v_style -> 'pageBreaks'), 'boolean') = 'boolean')),
       false) then
    return false;
  end if;

  for v_page in select e from jsonb_array_elements(p -> 'pages') e loop
    if not coalesce(
         jsonb_typeof(v_page) = 'object'
         and not exists (select 1 from jsonb_object_keys(v_page) k
                          where k not in ('id', 'title', 'filters', 'visuals'))
         and jsonb_typeof(v_page -> 'id') = 'string'
         and (v_page ->> 'id') ~ '^[a-z0-9][a-z0-9_-]{0,31}$'
         and jsonb_typeof(v_page -> 'title') = 'string'
         and char_length(v_page ->> 'title') between 1 and 80
         and public.bi_report_filters_valid(v_page -> 'filters')
         and public.bi_report_filters_narrow(p -> 'reportFilters', v_page -> 'filters')
         and jsonb_typeof(coalesce(v_page -> 'visuals', '[]'::jsonb)) = 'array'
         and not ((v_page ->> 'id') = any (v_ids)), false) then
      return false;
    end if;
    v_ids := v_ids || (v_page ->> 'id');
    v_orders := '{}';
    v_above := coalesce(nullif(p -> 'reportFilters', 'null'::jsonb), '[]'::jsonb)
            || coalesce(nullif(v_page -> 'filters', 'null'::jsonb), '[]'::jsonb);
    for v_vis in select e from jsonb_array_elements(coalesce(v_page -> 'visuals', '[]'::jsonb)) e loop
      v_visuals := v_visuals + 1;
      v_type := v_vis ->> 'type';
      if v_visuals > 24 or not coalesce(
           jsonb_typeof(v_vis) = 'object'
           and not exists (select 1 from jsonb_object_keys(v_vis) k
                            where k not in ('id', 'type', 'metricId', 'metricVersion', 'dimension',
                                            'filters', 'sort', 'format', 'layout', 'interaction',
                                            'drill', 'text', 'style'))
           and jsonb_typeof(v_vis -> 'id') = 'string'
           and (v_vis ->> 'id') ~ '^[a-z0-9][a-z0-9_-]{0,31}$'
           and not ((v_vis ->> 'id') = any (v_ids))
           and v_type in ('kpi', 'line', 'bar', 'stackedBar', 'table', 'text')
           -- a text carries no metric; every other visual has one
           and ((v_type = 'text') = (coalesce(v_vis -> 'metricId', 'null'::jsonb) = 'null'::jsonb))
           and (coalesce(v_vis -> 'metricId', 'null'::jsonb) = 'null'::jsonb or (
                  jsonb_typeof(v_vis -> 'metricId') = 'string'
                  and (v_vis ->> 'metricId') ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
                  and char_length(v_vis ->> 'metricId') <= 64))
           and jsonb_typeof(v_vis -> 'metricVersion') = 'number'
           and (v_vis ->> 'metricVersion') ~ '^[0-9]{1,2}$'
           and (v_vis ->> 'metricVersion')::int between 1 and 99
           and (coalesce(v_vis -> 'dimension', 'null'::jsonb) = 'null'::jsonb or (
                  jsonb_typeof(v_vis -> 'dimension') = 'string'
                  and (v_vis ->> 'dimension') = any (public.bi_report_dimensions())))
           and public.bi_report_filters_valid(v_vis -> 'filters')
           and public.bi_report_filters_narrow(v_above, v_vis -> 'filters')
           and coalesce(v_vis ->> 'sort', 'natural') in ('natural', 'value_desc', 'value_asc')
           and coalesce(v_vis ->> 'format', 'auto') in ('auto', 'number', 'percent', 'currency')
           and coalesce(v_vis ->> 'interaction', 'filter') in ('filter', 'none')
           and (coalesce(v_vis -> 'drill', 'null'::jsonb) = 'null'::jsonb or (
                  jsonb_typeof(v_vis -> 'drill') = 'string'
                  and (v_vis ->> 'drill') ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$'
                  and char_length(v_vis ->> 'drill') <= 64))
           -- plain content only, and only on a text visual
           and (coalesce(v_vis -> 'text', 'null'::jsonb) = 'null'::jsonb
                  and v_type <> 'text'
                or jsonb_typeof(v_vis -> 'text') = 'string'
                  and v_type = 'text'
                  and char_length(v_vis ->> 'text') <= 500)
           -- presentation only (#2580): a heading, a description, the legend,
           -- value labels, a permitted palette, a line's axis, the source note
           and (coalesce(v_vis -> 'style', 'null'::jsonb) = 'null'::jsonb or (
                  jsonb_typeof(v_vis -> 'style') = 'object'
                  and not exists (select 1 from jsonb_object_keys(v_vis -> 'style') k
                                   where k not in ('title', 'description', 'legend', 'labels',
                                                   'palette', 'axis', 'note'))
                  and coalesce(jsonb_typeof(v_vis -> 'style' -> 'title'), 'string') = 'string'
                  and char_length(coalesce(v_vis -> 'style' ->> 'title', 'x')) between 1 and 80
                  and coalesce(v_vis -> 'style' ->> 'title', '') !~ '[\x01-\x1f\x7f]'
                  and coalesce(jsonb_typeof(v_vis -> 'style' -> 'description'), 'string') = 'string'
                  and char_length(coalesce(v_vis -> 'style' ->> 'description', 'x')) between 1 and 200
                  and coalesce(v_vis -> 'style' ->> 'description', '') !~ '[\x01-\x1f\x7f]'
                  and coalesce(jsonb_typeof(v_vis -> 'style' -> 'legend'), 'boolean') = 'boolean'
                  and coalesce(jsonb_typeof(v_vis -> 'style' -> 'labels'), 'boolean') = 'boolean'
                  and coalesce(jsonb_typeof(v_vis -> 'style' -> 'note'), 'boolean') = 'boolean'
                  and coalesce(v_vis -> 'style' ->> 'palette', 'standard') in ('standard', 'contrast', 'mono')
                  and coalesce(v_vis -> 'style' ->> 'axis', 'zero') in ('zero', 'fit')))
           and jsonb_typeof(v_vis -> 'layout') = 'object'
           and not exists (select 1 from jsonb_object_keys(v_vis -> 'layout') k
                            where k not in ('order', 'span', 'height'))
           and (v_vis -> 'layout' ->> 'order') ~ '^[0-9]{1,3}$'
           and (v_vis -> 'layout' ->> 'order')::int <= 255
           and (v_vis -> 'layout' ->> 'span') ~ '^[0-9]{1,2}$'
           and (v_vis -> 'layout' ->> 'span')::int between 1 and 12
           and (v_vis -> 'layout' ->> 'height') ~ '^[0-9]{1,2}$'
           and (v_vis -> 'layout' ->> 'height')::int between 1 and 12
           and not (((v_vis -> 'layout' ->> 'order')::int) = any (v_orders)), false) then
        return false;
      end if;
      v_ids := v_ids || (v_vis ->> 'id');
      v_orders := v_orders || ((v_vis -> 'layout' ->> 'order')::int);
    end loop;
  end loop;
  return true;
exception when others then
  return false;
end;
$function$
