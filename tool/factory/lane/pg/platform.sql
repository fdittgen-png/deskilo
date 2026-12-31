-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the hosted platform provides before the first migration: roles, schemas, and the tables the migrations and tests use.
create role anon nologin noinherit; create role authenticated nologin noinherit; create role service_role nologin noinherit bypassrls;
create role authenticator login noinherit; grant anon, authenticated, service_role to authenticator; grant anon, authenticated, service_role to postgres;
create role supabase_admin login superuser bypassrls; create role supabase_auth_admin login noinherit createrole; create role supabase_storage_admin login noinherit createrole;
create role dashboard_user createdb createrole; create role supabase_realtime_admin nologin noinherit; create role supabase_functions_admin login noinherit createrole; create role pgbouncer login;
create schema extensions; grant usage on schema extensions to anon, authenticated, service_role, supabase_auth_admin, supabase_storage_admin;
create extension pgcrypto with schema extensions; create extension "uuid-ossp" with schema extensions;
grant usage on schema public to anon, authenticated, service_role; grant all on schema public to postgres;
alter default privileges in schema public grant all on tables to postgres, anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to postgres, anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to postgres, anon, authenticated, service_role;
create publication supabase_realtime;
create schema supabase_migrations; create table supabase_migrations.schema_migrations (version text primary key, statements text[], name text);

create schema auth; grant usage on schema auth to anon, authenticated, service_role, supabase_auth_admin;
create type auth.aal_level as enum ('aal1', 'aal2', 'aal3'); create type auth.code_challenge_method as enum ('s256', 'plain');
create type auth.oauth_registration_type as enum ('dynamic', 'manual'); create type auth.oauth_client_type as enum ('public', 'confidential');
create type auth.oauth_response_type as enum ('code'); create type auth.oauth_authorization_status as enum ('pending', 'approved', 'denied', 'expired');
create function auth.uid() returns uuid language sql stable as $f$ select coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'))::uuid $f$;
create function auth.role() returns text language sql stable as $f$ select coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'))::text $f$;
create function auth.email() returns text language sql stable as $f$ select coalesce(nullif(current_setting('request.jwt.claim.email', true), ''), (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'email'))::text $f$;
create function auth.jwt() returns jsonb language sql stable as $f$ select coalesce(nullif(current_setting('request.jwt.claim', true), ''), nullif(current_setting('request.jwt.claims', true), ''))::jsonb $f$;
create table auth.users (instance_id uuid, id uuid primary key, aud varchar(255), role varchar(255), email varchar(255), encrypted_password varchar(255), email_confirmed_at timestamptz, invited_at timestamptz,
  confirmation_token varchar(255), confirmation_sent_at timestamptz, recovery_token varchar(255), recovery_sent_at timestamptz, email_change_token_new varchar(255), email_change varchar(255), email_change_sent_at timestamptz,
  last_sign_in_at timestamptz, raw_app_meta_data jsonb, raw_user_meta_data jsonb, is_super_admin boolean, created_at timestamptz, updated_at timestamptz, phone text unique default null, phone_confirmed_at timestamptz,
  phone_change text default '', phone_change_token varchar(255) default '', phone_change_sent_at timestamptz, confirmed_at timestamptz generated always as (least(email_confirmed_at, phone_confirmed_at)) stored,
  email_change_token_current varchar(255) default '', email_change_confirm_status smallint default 0 check (email_change_confirm_status between 0 and 2), banned_until timestamptz,
  reauthentication_token varchar(255) default '', reauthentication_sent_at timestamptz, is_sso_user boolean not null default false, deleted_at timestamptz, is_anonymous boolean not null default false);
create unique index users_email_partial_key on auth.users (email) where is_sso_user = false;
create table auth.identities (provider_id text not null, user_id uuid not null references auth.users(id) on delete cascade, identity_data jsonb not null, provider text not null, last_sign_in_at timestamptz,
  created_at timestamptz, updated_at timestamptz, email text generated always as (lower(identity_data ->> 'email')) stored, id uuid primary key default gen_random_uuid(), unique (provider_id, provider));
create table auth.sessions (id uuid primary key, user_id uuid not null references auth.users(id) on delete cascade, created_at timestamptz, updated_at timestamptz, factor_id uuid, aal auth.aal_level, not_after timestamptz,
  refreshed_at timestamp, user_agent text, ip inet, tag text, oauth_client_id uuid, refresh_token_hmac_key text, refresh_token_counter bigint, scopes text);
create table auth.refresh_tokens (instance_id uuid, id bigserial primary key, token varchar(255) unique, user_id varchar(255), revoked boolean, created_at timestamptz, updated_at timestamptz, parent varchar(255), session_id uuid references auth.sessions(id) on delete cascade);
create table auth.audit_log_entries (instance_id uuid, id uuid primary key, payload json, created_at timestamptz, ip_address varchar(64) not null default '');
create table auth.oauth_clients (id uuid primary key, client_secret_hash text, registration_type auth.oauth_registration_type not null, redirect_uris text not null, grant_types text not null, client_name text, client_uri text, logo_uri text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), deleted_at timestamptz, client_type auth.oauth_client_type not null default 'confidential',
  token_endpoint_auth_method text not null check (token_endpoint_auth_method in ('client_secret_basic', 'client_secret_post', 'none')));
create table auth.oauth_authorizations (id uuid primary key, authorization_id text not null unique, client_id uuid not null references auth.oauth_clients(id) on delete cascade, user_id uuid references auth.users(id) on delete cascade,
  redirect_uri text not null, scope text not null, state text, resource text, code_challenge text, code_challenge_method auth.code_challenge_method, response_type auth.oauth_response_type not null default 'code',
  status auth.oauth_authorization_status not null default 'pending', authorization_code text unique, created_at timestamptz not null default now(), expires_at timestamptz not null default now() + interval '3 minutes', approved_at timestamptz, nonce text);
create table auth.oauth_consents (id uuid primary key, user_id uuid not null references auth.users(id) on delete cascade, client_id uuid not null references auth.oauth_clients(id) on delete cascade, scopes text not null,
  granted_at timestamptz not null default now(), revoked_at timestamptz, unique (user_id, client_id));
create table auth.custom_oauth_providers (id uuid primary key default gen_random_uuid(), provider_type text not null check (provider_type in ('oauth2', 'oidc')), identifier text not null unique, name text not null, client_id text not null,
  client_secret text not null, acceptable_client_ids text[] not null default '{}', scopes text[] not null default '{}', pkce_enabled boolean not null default true, attribute_mapping jsonb not null default '{}',
  authorization_params jsonb not null default '{}', enabled boolean not null default true, email_optional boolean not null default false, issuer text, discovery_url text, skip_nonce_check boolean not null default false,
  cached_discovery jsonb, discovery_cached_at timestamptz, authorization_url text, token_url text, userinfo_url text, jwks_uri text, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
alter table auth.users enable row level security; alter table auth.identities enable row level security; alter table auth.sessions enable row level security; alter table auth.refresh_tokens enable row level security;
alter table auth.audit_log_entries enable row level security;
grant all on all tables in schema auth to postgres, dashboard_user, supabase_auth_admin; grant execute on all functions in schema auth to public;

create schema storage; grant usage on schema storage to anon, authenticated, service_role, postgres;
create table storage.buckets (id text primary key, name text not null unique, owner uuid, created_at timestamptz default now(), updated_at timestamptz default now(), public boolean default false, avif_autodetection boolean default false,
  file_size_limit bigint, allowed_mime_types text[], owner_id text, type text not null default 'STANDARD');
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id), name text, owner uuid, created_at timestamptz default now(), updated_at timestamptz default now(),
  last_accessed_at timestamptz default now(), metadata jsonb, path_tokens text[] generated always as (string_to_array(name, '/')) stored, version text, owner_id text, user_metadata jsonb);
create unique index bucketid_objname on storage.objects (bucket_id, name);
alter table storage.buckets enable row level security; alter table storage.objects enable row level security;
create function storage.foldername(name text) returns text[] language plpgsql immutable as $f$ declare _parts text[]; begin select string_to_array(name, '/') into _parts; return _parts[1:array_length(_parts, 1) - 1]; end $f$;
create function storage.filename(name text) returns text language plpgsql as $f$ declare _parts text[]; begin select string_to_array(name, '/') into _parts; return _parts[array_length(_parts, 1)]; end $f$;
create function storage.extension(name text) returns text language plpgsql as $f$ begin return reverse(split_part(reverse(storage.filename(name)), '.', 1)); end $f$;
-- The hosted storage lets nobody delete a row of a file by a plain statement: only its own service may, or a transaction that says so.
create function storage.protect_delete() returns trigger language plpgsql as $f$ begin if coalesce(current_setting('storage.allow_delete_query', true), 'false') <> 'true' then raise exception 'Direct deletion from storage tables is not allowed. Use the Storage API instead.' using errcode = '42501'; end if; return null; end $f$;
create trigger protect_buckets_delete before delete on storage.buckets for each statement execute function storage.protect_delete();
create trigger protect_objects_delete before delete on storage.objects for each statement execute function storage.protect_delete();
grant all on all tables in schema storage to anon, authenticated, service_role, postgres; grant execute on all functions in schema storage to public;

create schema vault; grant usage on schema vault to service_role;
create table vault.secrets (id uuid primary key default gen_random_uuid(), name text, description text not null default '', secret text not null, key_id uuid, nonce bytea, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create unique index secrets_name_idx on vault.secrets (name) where name is not null;
create view vault.decrypted_secrets as select id, name, description, secret, secret as decrypted_secret, key_id, nonce, created_at, updated_at from vault.secrets;
create function vault.create_secret(new_secret text, new_name text default null, new_description text default '', new_key_id uuid default null) returns uuid language sql security definer set search_path = '' set vault.door = 'open' as
  $f$ insert into vault.secrets (secret, name, description) values ($1, $2, $3) returning id $f$;
create function vault.update_secret(secret_id uuid, new_secret text default null, new_name text default null, new_description text default null, new_key_id uuid default null) returns void language sql security definer set search_path = '' set vault.door = 'open' as
  $f$ update vault.secrets s set secret = coalesce($2, s.secret), name = coalesce($3, s.name), description = coalesce($4, s.description), updated_at = now() where s.id = $1 $f$;
-- 25 Dec: the server's role reads and deletes secrets and writes them only through these two functions. A superuser runs here,
-- so a trigger refuses what the server refuses (a test that updated the table was red on the server only).
create function vault.server_refuses() returns trigger language plpgsql set search_path = '' as $f$ begin
  if current_setting('vault.door', true) = 'open' then return null; end if;
  raise insufficient_privilege using message = 'permission denied for table secrets',
    hint = 'The server lets nobody write secrets but vault.create_secret and vault.update_secret.'; end $f$;
create trigger server_refuses before insert or update on vault.secrets for each statement execute function vault.server_refuses();
revoke execute on all functions in schema vault from public; grant execute on all functions in schema vault to service_role, postgres; grant select, delete on vault.secrets, vault.decrypted_secrets to service_role;
