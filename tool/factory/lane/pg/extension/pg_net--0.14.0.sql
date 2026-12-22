-- SPDX-License-Identifier: AGPL-3.0-or-later
create schema net;
create domain net.http_method as text check (value ilike 'get' or value ilike 'post' or value ilike 'delete');
create table net.http_request_queue (id bigserial, method net.http_method not null, url text not null, headers jsonb, body bytea, timeout_milliseconds int not null);
create table net._http_response (id bigint, status_code int, content_type text, headers jsonb, content text, timed_out bool, error_msg text, created timestamptz not null default now());
create function net.http_post(url text, body jsonb default '{}'::jsonb, params jsonb default '{}'::jsonb, headers jsonb default '{"Content-Type": "application/json"}'::jsonb, timeout_milliseconds int default 5000) returns bigint language sql security definer as
  $f$ insert into net.http_request_queue (method, url, headers, body, timeout_milliseconds) values ('POST', $1, $4, convert_to($2::text, 'UTF8'), $5) returning id $f$;
create function net.http_get(url text, params jsonb default '{}'::jsonb, headers jsonb default '{}'::jsonb, timeout_milliseconds int default 5000) returns bigint language sql security definer as
  $f$ insert into net.http_request_queue (method, url, headers, timeout_milliseconds) values ('GET', $1, $3, $4) returning id $f$;
grant usage on schema net to anon, authenticated, service_role;
grant all on all functions in schema net to anon, authenticated, service_role;
