-- Bora, Uruguaiana! — migração de reconciliação (03)
-- Aplicar no SQL Editor do Supabase, projeto "Bora Uruguaiana", UMA vez
-- (é idempotente: rodar de novo não duplica nem apaga).
--
-- Por que esta migração existe: o banco real nasceu de um esquema antigo
-- (profiles com email/name/role; events/places com id text; tabelas
-- deals/promos/reviews/submissions etc.), enquanto o app publicado espera o
-- esquema de 01-schema.sql (account_type/display_name/status, businesses,
-- reports, am_i_admin(), admin_*). O 01 NÃO deve ser aplicado por cima.
--
-- Princípios:
--   * Aditiva e transacional: nada é apagado; tabelas antigas e o único
--     perfil existente são preservados. Se algo falhar, tudo volta atrás.
--   * events/places mantêm id text (views e funções antigas dependem dele),
--     mas novos registros nascem com id em formato UUID, que é o que o app
--     valida no cliente e o que admin_remove_event(uuid) recebe.
--   * profiles.email nunca é público: anon não lê profiles; authenticated
--     só lê o próprio perfil (admin lê todos).
--   * Ninguém vira admin sozinho: role/status/account_type são travados por
--     gatilho e por privilégio de coluna; admin é admin_users e/ou
--     role='admin', definidos só aqui (SQL Editor) ou por função admin_*.
--   * RLS ligado em tudo que esta migração toca; sem política = sem acesso.
-- Nenhum segredo neste arquivo. O e-mail do dono aparece só no vínculo
-- final do administrador, como autorizado.

begin;

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. profiles: adicionar colunas do app sem perder email/name/avatar/role
-- ---------------------------------------------------------------------------

alter table public.profiles
  add column if not exists account_type text not null default 'pf',
  add column if not exists display_name text not null default '',
  add column if not exists status text not null default 'active',
  add column if not exists blocked_reason text,
  add column if not exists blocked_at timestamptz,
  add column if not exists blocked_by uuid references auth.users (id),
  add column if not exists updated_at timestamptz not null default now();

-- O app insere só (id, account_type, display_name); as colunas antigas não
-- podem travar esse insert. O gatilho de insert abaixo preenche email/name/
-- avatar a partir de auth.users.
alter table public.profiles alter column email drop not null;
alter table public.profiles alter column name drop not null;
alter table public.profiles alter column avatar_url drop not null;

update public.profiles
   set display_name = left(coalesce(nullif(display_name, ''), name, ''), 60),
       account_type = case when account_type in ('pf', 'empresa')
                           then account_type else 'pf' end,
       status = case when status in ('active', 'blocked')
                     then status else 'active' end,
       role = case when role in ('user', 'admin') then role else 'user' end;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_account_type_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_account_type_check
      check (account_type in ('pf', 'empresa'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_status_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_status_check
      check (status in ('active', 'blocked'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_role_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_role_check
      check (role in ('user', 'admin'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_display_name_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_display_name_check
      check (char_length(display_name) <= 60);
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_blocked_reason_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_blocked_reason_check
      check (blocked_reason is null or char_length(blocked_reason) <= 300);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 2. Tabelas novas do app (conforme 01-schema.sql)
-- ---------------------------------------------------------------------------

-- Quem é administrador. Sem política para anon/authenticated: cliente
-- nenhum lê nem escreve aqui; só SQL Editor e funções security definer.
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  note text check (note is null or char_length(note) <= 200),
  created_at timestamptz not null default now()
);

create table if not exists public.businesses (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  description text not null default '' check (char_length(description) <= 500),
  category text not null default 'comercio'
    check (category in ('comercio','alimentacao','bar_noite','servicos','cultura','turismo','outro')),
  address_text text not null default '' check (char_length(address_text) <= 160),
  neighborhood text not null default '' check (char_length(neighborhood) <= 80),
  instagram_url text check (instagram_url is null or instagram_url ~ '^https://(www\.)?instagram\.com/'),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'suspended')),
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.business_hours (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  weekday smallint not null check (weekday between 0 and 6), -- 0=domingo
  opens_at time not null,
  closes_at time not null,
  closes_next_day boolean not null default false,
  unique (business_id, weekday, opens_at)
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  target_type text not null check (target_type in ('event', 'business', 'profile', 'place')),
  target_id uuid not null,
  reason text not null
    check (reason in ('golpe','falso','palavrao','abuso','ilegal','dado_pessoal','outro')),
  details text not null default '' check (char_length(details) <= 800),
  status text not null default 'open'
    check (status in ('open', 'reviewing', 'resolved', 'dismissed')),
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid not null references auth.users (id),
  action text not null check (char_length(action) between 2 and 60),
  target_type text not null check (char_length(target_type) between 2 and 40),
  target_id uuid,
  reason text check (reason is null or char_length(reason) <= 300),
  created_at timestamptz not null default now()
);

-- Pagamento: cliente nunca escreve; só o provedor via servidor/webhook.
create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_id text references public.events (id) on delete set null,
  provider text not null check (char_length(provider) between 2 and 40),
  provider_payment_id text unique,
  amount_cents integer not null check (amount_cents > 0),
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'failed', 'refunded', 'cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  provider text not null check (char_length(provider) between 2 and 40),
  provider_subscription_id text unique,
  amount_cents integer not null check (amount_cents > 0),
  status text not null default 'pending'
    check (status in ('pending', 'active', 'past_due', 'cancelled')),
  current_period_end timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 3. events/places antigos: adicionar colunas do app, manter id text
--    Novos ids nascem em formato UUID (gen_random_uuid()::text).
-- ---------------------------------------------------------------------------

alter table public.events alter column id set default gen_random_uuid()::text;
alter table public.events
  add column if not exists organizer_id uuid references public.profiles (id) on delete cascade,
  add column if not exists business_id uuid references public.businesses (id) on delete set null,
  add column if not exists description text not null default '',
  add column if not exists category text not null default 'cultura',
  add column if not exists period text not null default 'dia',
  add column if not exists location_text text not null default '',
  add column if not exists starts_at timestamptz,
  add column if not exists ends_at timestamptz,
  add column if not exists status text not null default 'draft',
  add column if not exists price_cents integer not null default 500,
  add column if not exists published_at timestamptz,
  add column if not exists removed_by uuid references auth.users (id),
  add column if not exists removed_reason text;

update public.events
   set location_text = coalesce(nullif(location_text, ''), place, ''),
       description = coalesce(nullif(description, ''), note, ''),
       category = case when category in ('esporte','jovens','rimas','cursos','cultura','natureza','noite')
                       then category else 'cultura' end,
       period = case when period in ('dia','noite','madrugada') then period else 'dia' end,
       status = case when status in ('draft','pending_payment','published','cancelled','removed')
                     then status else 'draft' end;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'events_category_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_category_check
      check (category in ('esporte','jovens','rimas','cursos','cultura','natureza','noite'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'events_period_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_period_check
      check (period in ('dia','noite','madrugada'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'events_status_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_status_check
      check (status in ('draft','pending_payment','published','cancelled','removed'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'events_ends_after_starts_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_ends_after_starts_check
      check (ends_at is null or starts_at is null or ends_at > starts_at);
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'events_price_cents_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_price_cents_check
      check (price_cents >= 0);
  end if;
end $$;

alter table public.places alter column id set default gen_random_uuid()::text;
alter table public.places
  add column if not exists detail text not null default '',
  add column if not exists location_text text not null default '',
  add column if not exists kind text not null default 'turismo',
  add column if not exists photo_url text,
  add column if not exists status text not null default 'draft';

update public.places
   set detail = coalesce(nullif(detail, ''), note, ''),
       location_text = coalesce(nullif(location_text, ''), address, area, ''),
       kind = case when kind in ('turismo','arredores') then kind else 'turismo' end,
       status = case when status in ('draft','published','removed') then status else 'draft' end;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'places_kind_check'
                    and conrelid = 'public.places'::regclass) then
    alter table public.places add constraint places_kind_check
      check (kind in ('turismo','arredores'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'places_status_check'
                    and conrelid = 'public.places'::regclass) then
    alter table public.places add constraint places_status_check
      check (status in ('draft','published','removed'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'places_photo_url_check'
                    and conrelid = 'public.places'::regclass) then
    alter table public.places add constraint places_photo_url_check
      check (photo_url is null or photo_url ~ '^https://');
  end if;
end $$;

-- Interesses ("vou ir" / "tenho interesse") com FK para os ids text reais.
create table if not exists public.interests (
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_id text references public.events (id) on delete cascade,
  place_id text references public.places (id) on delete cascade,
  kind text not null check (kind in ('vou', 'interesse')),
  created_at timestamptz not null default now(),
  check ((event_id is null) <> (place_id is null)),
  unique (user_id, event_id),
  unique (user_id, place_id)
);

create index if not exists idx_events_public
  on public.events (status, starts_at);
create index if not exists idx_businesses_public
  on public.businesses (status);
create index if not exists idx_reports_open
  on public.reports (status, created_at);
create index if not exists idx_interests_event on public.interests (event_id);
create index if not exists idx_interests_place on public.interests (place_id);

-- ---------------------------------------------------------------------------
-- 4. Funções de apoio (security definer, search_path travado, sem recursão)
-- ---------------------------------------------------------------------------

-- Admin é quem está em admin_users OU tem role='admin'. As duas fontes são
-- escritas só pelo SQL Editor / funções admin_*; o cliente não altera
-- nenhuma (privilégio de coluna + gatilho abaixo).
create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = public
set row_security = off
as $$
  select auth.uid() is not null and (
    exists (select 1 from public.admin_users where user_id = auth.uid())
    or exists (select 1 from public.profiles
                where id = auth.uid() and role = 'admin')
  );
$$;

create or replace function public.am_i_admin()
returns boolean
language sql stable security definer set search_path = public
as $$ select public.is_admin(); $$;

create or replace function public.is_active_user()
returns boolean
language sql stable security definer set search_path = public
set row_security = off
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and status = 'active'
  );
$$;

-- Para a política pública de events: anon/terceiros não leem profiles
-- (email protegido), então a checagem "organizador ativo?" é por função.
create or replace function public.profile_is_active(p_id uuid)
returns boolean
language sql stable security definer set search_path = public
set row_security = off
as $$
  select exists (
    select 1 from public.profiles
    where id = p_id and status = 'active'
  );
$$;

-- Primeiro login (Google): preenche colunas antigas E novas. Metadado do
-- cliente é não confiável: tipo só pf/empresa, nome cortado, sempre
-- role='user' e status='active' (admin nunca nasce do cadastro).
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
set row_security = off
as $$
begin
  insert into public.profiles
    (id, email, name, avatar_url, display_name, account_type, status, role)
  values (
    new.id,
    new.email,
    left(coalesce(new.raw_user_meta_data ->> 'full_name',
                  new.raw_user_meta_data ->> 'name', ''), 120),
    new.raw_user_meta_data ->> 'avatar_url',
    left(coalesce(new.raw_user_meta_data ->> 'display_name',
                  new.raw_user_meta_data ->> 'full_name',
                  new.raw_user_meta_data ->> 'name', ''), 60),
    case when new.raw_user_meta_data ->> 'account_type' = 'empresa'
         then 'empresa' else 'pf' end,
    'active',
    'user'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Insert direto pelo cliente (fallback do app): completa email/name/avatar
-- a partir de auth.users e força role/status seguros. SQL Editor
-- (auth.uid() nulo) e admin passam sem trava.
create or replace function public.prepare_profile_insert()
returns trigger
language plpgsql security definer set search_path = public
set row_security = off
as $$
declare
  v_email text;
  v_meta jsonb;
begin
  select email, raw_user_meta_data into v_email, v_meta
    from auth.users where id = new.id;
  new.email := coalesce(nullif(new.email, ''), v_email);
  new.name := left(coalesce(nullif(new.name, ''),
                     v_meta ->> 'full_name', v_meta ->> 'name', ''), 120);
  new.avatar_url := coalesce(new.avatar_url, v_meta ->> 'avatar_url');
  new.display_name := left(coalesce(nullif(new.display_name, ''), new.name, ''), 60);
  if auth.uid() is not null and not public.is_admin() then
    new.role := 'user';
    new.status := 'active';
    new.blocked_reason := null;
    new.blocked_at := null;
    new.blocked_by := null;
  end if;
  return new;
end;
$$;

drop trigger if exists prepare_profile_insert on public.profiles;
create trigger prepare_profile_insert
  before insert on public.profiles
  for each row execute function public.prepare_profile_insert();

-- Update pelo próprio usuário nunca muda role/status/tipo/bloqueio/email/id.
create or replace function public.protect_profile_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  new.updated_at := now();
  if auth.uid() is not null and not public.is_admin() then
    new.id := old.id;
    new.email := old.email;
    new.role := old.role;
    new.status := old.status;
    new.account_type := old.account_type;
    new.blocked_reason := old.blocked_reason;
    new.blocked_at := old.blocked_at;
    new.blocked_by := old.blocked_by;
    new.created_at := old.created_at;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_profile on public.profiles;
create trigger protect_profile
  before update on public.profiles
  for each row execute function public.protect_profile_fields();

-- Empresa: dono não aprova a si mesmo; revisão só ADM/servidor.
create or replace function public.protect_business_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  new.updated_at := now();
  if auth.uid() is not null and not public.is_admin() then
    new.owner_id := old.owner_id;
    new.status := old.status;
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_business on public.businesses;
create trigger protect_business
  before update on public.businesses
  for each row execute function public.protect_business_fields();

-- Evento: dono edita rascunho, mas NÃO se publica sozinho. Publicação só
-- depois de pagamento confirmado no servidor (service role) ou pelo ADM.
create or replace function public.protect_event_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  new.updated_at := now();
  if auth.uid() is not null and not public.is_admin() then
    new.id := old.id;
    new.organizer_id := old.organizer_id;
    new.created_by := old.created_by;
    new.price_cents := old.price_cents;
    new.removed_by := old.removed_by;
    new.removed_reason := old.removed_reason;
    if new.status = 'published' and old.status <> 'published' then
      new.status := old.status;
    end if;
    if old.status = 'removed' then
      new.status := 'removed';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_event on public.events;
create trigger protect_event
  before update on public.events
  for each row execute function public.protect_event_fields();

-- ---------------------------------------------------------------------------
-- 5. Ações do administrador (conferem is_admin() e auditam)
-- ---------------------------------------------------------------------------

create or replace function public.admin_block_user(p_user uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public
set row_security = off
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  if p_user = auth.uid() then raise exception 'administrador não bloqueia a si mesmo'; end if;
  update public.profiles
     set status = 'blocked', blocked_reason = left(p_reason, 300),
         blocked_at = now(), blocked_by = auth.uid()
   where id = p_user;
  if not found then raise exception 'usuário não encontrado'; end if;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'block_user', 'profile', p_user, left(p_reason, 300));
end;
$$;

create or replace function public.admin_unblock_user(p_user uuid)
returns void
language plpgsql security definer set search_path = public
set row_security = off
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  update public.profiles
     set status = 'active', blocked_reason = null, blocked_at = null, blocked_by = null
   where id = p_user;
  if not found then raise exception 'usuário não encontrado'; end if;
  insert into public.moderation_actions (admin_id, action, target_type, target_id)
  values (auth.uid(), 'unblock_user', 'profile', p_user);
end;
$$;

create or replace function public.admin_review_business(p_business uuid, p_status text)
returns void
language plpgsql security definer set search_path = public
set row_security = off
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  if p_status not in ('approved', 'rejected', 'suspended', 'pending') then
    raise exception 'status inválido';
  end if;
  update public.businesses
     set status = p_status, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_business;
  if not found then raise exception 'empresa não encontrada'; end if;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'review_business', 'business', p_business, p_status);
end;
$$;

-- events.id é text no banco real; o app manda uuid. Comparação por texto.
create or replace function public.admin_remove_event(p_event uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public
set row_security = off
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  update public.events
     set status = 'removed', removed_by = auth.uid(),
         removed_reason = left(p_reason, 300)
   where id = p_event::text;
  if not found then raise exception 'evento não encontrado'; end if;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'remove_event', 'event', p_event, left(p_reason, 300));
end;
$$;

create or replace function public.admin_review_report(p_report uuid, p_status text)
returns void
language plpgsql security definer set search_path = public
set row_security = off
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  if p_status not in ('reviewing', 'resolved', 'dismissed', 'open') then
    raise exception 'status inválido';
  end if;
  update public.reports
     set status = p_status, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_report;
  if not found then raise exception 'denúncia não encontrada'; end if;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'review_report', 'report', p_report, p_status);
end;
$$;

revoke all on function public.admin_block_user(uuid, text) from public, anon;
revoke all on function public.admin_unblock_user(uuid) from public, anon;
revoke all on function public.admin_review_business(uuid, text) from public, anon;
revoke all on function public.admin_remove_event(uuid, text) from public, anon;
revoke all on function public.admin_review_report(uuid, text) from public, anon;
revoke all on function public.am_i_admin() from public, anon;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.prepare_profile_insert() from public, anon, authenticated;
revoke all on function public.protect_profile_fields() from public, anon, authenticated;
revoke all on function public.protect_business_fields() from public, anon, authenticated;
revoke all on function public.protect_event_fields() from public, anon, authenticated;
grant execute on function public.admin_block_user(uuid, text) to authenticated;
grant execute on function public.admin_unblock_user(uuid) to authenticated;
grant execute on function public.admin_review_business(uuid, text) to authenticated;
grant execute on function public.admin_remove_event(uuid, text) to authenticated;
grant execute on function public.admin_review_report(uuid, text) to authenticated;
grant execute on function public.am_i_admin() to authenticated;
-- Políticas RLS chamam is_admin()/is_active_user() como o papel que consulta.
revoke all on function public.is_admin() from public;
revoke all on function public.is_active_user() from public, anon;
revoke all on function public.profile_is_active(uuid) from public;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.is_active_user() to authenticated;
grant execute on function public.profile_is_active(uuid) to anon, authenticated;

-- Funções administrativas ANTIGAS: corpo não auditado nesta migração.
-- Tira o execute do cliente (anon/authenticated) para ninguém se eleger
-- admin por elas; o app publicado não as usa. Se uma tela antiga precisar,
-- auditar o corpo antes de devolver o grant.
do $$
declare
  v_sig text;
begin
  foreach v_sig in array array[
    'public.admin_delete_content(text, text)',
    'public.admin_review_claim(uuid, text)',
    'public.admin_review_submission(uuid, text)',
    'public.admin_set_role(uuid, text)',
    'public.admin_upsert_deal(text, jsonb)',
    'public.admin_upsert_event(text, jsonb)',
    'public.admin_upsert_place(text, jsonb)',
    'public.admin_upsert_promo(text, jsonb)',
    'public.rls_auto_enable()'
  ] loop
    if to_regprocedure(v_sig) is not null then
      execute format('revoke all on function %s from public, anon, authenticated', v_sig);
    end if;
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 6. RLS + grants (mínimo necessário; email nunca público)
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.admin_users enable row level security;
alter table public.businesses enable row level security;
alter table public.business_hours enable row level security;
alter table public.places enable row level security;
alter table public.events enable row level security;
alter table public.interests enable row level security;
alter table public.reports enable row level security;
alter table public.moderation_actions enable row level security;
alter table public.payments enable row level security;
alter table public.subscriptions enable row level security;

-- Recria as políticas das tabelas reconciliadas (as antigas de profiles/
-- events/places, ex.: leitura pública total, saem; tabelas antigas não
-- tocadas — deals/promos/reviews/submissions etc. — ficam como estão).
do $$
declare
  v_pol record;
begin
  for v_pol in
    select schemaname, tablename, policyname
      from pg_policies
     where schemaname = 'public'
       and tablename in ('profiles','events','places','businesses',
                         'business_hours','interests','reports',
                         'moderation_actions','payments','subscriptions',
                         'admin_users')
  loop
    execute format('drop policy %I on %I.%I',
                   v_pol.policyname, v_pol.schemaname, v_pol.tablename);
  end loop;
end $$;

revoke all on table public.profiles, public.admin_users, public.businesses,
  public.business_hours, public.places, public.events, public.interests,
  public.reports, public.moderation_actions, public.payments,
  public.subscriptions from anon, authenticated;

-- profiles: anon nada. authenticated lê o próprio (admin, todos) — é o que
-- permite o "return=representation" do insert do app sem vazar email de
-- terceiros. Insert só das colunas do app; update só nome/foto.
grant select on public.profiles to authenticated;
grant insert (id, account_type, display_name) on public.profiles to authenticated;
grant update (display_name, name, avatar_url) on public.profiles to authenticated;

create policy profiles_read_own_or_admin on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.is_admin());

create policy profiles_insert_own on public.profiles
  for insert to authenticated
  with check (id = auth.uid());

create policy profiles_update_own_or_admin on public.profiles
  for update to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());

-- businesses: público só aprovada; dono vê as próprias; ADM vê todas.
grant select on public.businesses, public.business_hours to anon, authenticated;
grant insert, update, delete on public.businesses, public.business_hours to authenticated;

create policy businesses_read on public.businesses
  for select to anon, authenticated
  using (status = 'approved' or owner_id = auth.uid() or public.is_admin());

create policy businesses_insert on public.businesses
  for insert to authenticated
  with check (
    owner_id = auth.uid()
    and public.is_active_user()
    and status = 'pending'
    and exists (select 1 from public.profiles p
                where p.id = auth.uid() and p.account_type = 'empresa')
  );

create policy businesses_update on public.businesses
  for update to authenticated
  using ((owner_id = auth.uid() and public.is_active_user()) or public.is_admin())
  with check ((owner_id = auth.uid() and public.is_active_user()) or public.is_admin());

create policy businesses_delete on public.businesses
  for delete to authenticated
  using (owner_id = auth.uid() or public.is_admin());

create policy business_hours_read on public.business_hours
  for select to anon, authenticated
  using (exists (select 1 from public.businesses b
                 where b.id = business_id
                   and (b.status = 'approved' or b.owner_id = auth.uid()
                        or public.is_admin())));

create policy business_hours_write on public.business_hours
  for all to authenticated
  using (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid() and public.is_active_user()))
  with check (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid() and public.is_active_user()));

-- places: curadoria do ADM; público só publicado.
grant select on public.places to anon, authenticated;
grant insert, update, delete on public.places to authenticated;

create policy places_read on public.places
  for select to anon, authenticated
  using (status = 'published' or public.is_admin());

create policy places_write_admin on public.places
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- events: público só publicado e de organizador não bloqueado (ou sem
-- organizador, curadoria); dono vê os próprios; ADM vê todos.
grant select on public.events to anon, authenticated;
grant insert, update, delete on public.events to authenticated;

create policy events_read on public.events
  for select to anon, authenticated
  using (
    (status = 'published' and (
       organizer_id is null
       or public.profile_is_active(organizer_id)))
    or organizer_id = auth.uid()
    or public.is_admin()
  );

create policy events_insert on public.events
  for insert to authenticated
  with check (
    organizer_id = auth.uid()
    and public.is_active_user()
    and status in ('draft', 'pending_payment')
  );

create policy events_update on public.events
  for update to authenticated
  using ((organizer_id = auth.uid() and public.is_active_user()) or public.is_admin())
  with check ((organizer_id = auth.uid() and public.is_active_user()) or public.is_admin());

create policy events_delete on public.events
  for delete to authenticated
  using (organizer_id = auth.uid() or public.is_admin());

-- interests: cada um só as próprias marcações.
grant select, insert, update, delete on public.interests to authenticated;

create policy interests_read_own on public.interests
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create policy interests_insert on public.interests
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user());

create policy interests_update on public.interests
  for update to authenticated
  using (user_id = auth.uid() and public.is_active_user())
  with check (user_id = auth.uid() and public.is_active_user());

create policy interests_delete on public.interests
  for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- reports: usuário ativo denuncia e vê as próprias; ADM lê todas e resolve
-- pelas funções admin_*. Sem update/delete para o cliente.
grant select, insert on public.reports to authenticated;

create policy reports_insert on public.reports
  for insert to authenticated
  with check (reporter_id = auth.uid() and public.is_active_user() and status = 'open');

create policy reports_read on public.reports
  for select to authenticated
  using (reporter_id = auth.uid() or public.is_admin());

-- auditoria: só ADM lê; escrita só pelas funções admin_*.
grant select on public.moderation_actions to authenticated;

create policy moderation_read_admin on public.moderation_actions
  for select to authenticated
  using (public.is_admin());

-- pagamentos/assinaturas: dono lê os próprios; ADM lê tudo; escrita só
-- servidor (service role). Cliente nunca confirma pagamento.
grant select on public.payments, public.subscriptions to authenticated;

create policy payments_read on public.payments
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create policy subscriptions_read on public.subscriptions
  for select to authenticated
  using (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid()));

-- admin_users: nenhuma política e nenhum grant = cliente sem acesso.

-- ---------------------------------------------------------------------------
-- 7. Vínculo do dono como administrador único (por e-mail, exatamente um)
-- ---------------------------------------------------------------------------

do $$
declare
  v_owner uuid;
  v_count integer;
begin
  select count(*) into v_count
    from auth.users
   where lower(email) = lower('Vm79324@gmail.com');
  if v_count <> 1 then
    raise exception 'vínculo do administrador abortado: esperava exatamente 1 conta com o e-mail do dono, achei %', v_count;
  end if;

  select id into v_owner
    from auth.users
   where lower(email) = lower('Vm79324@gmail.com');

  insert into public.profiles
    (id, email, name, display_name, account_type, status, role)
  select u.id, u.email,
         left(coalesce(u.raw_user_meta_data ->> 'full_name',
                       u.raw_user_meta_data ->> 'name', ''), 120),
         left(coalesce(u.raw_user_meta_data ->> 'full_name',
                       u.raw_user_meta_data ->> 'name', ''), 60),
         'pf', 'active', 'admin'
    from auth.users u
   where u.id = v_owner
  on conflict (id) do update
     set account_type = 'pf',
         status = 'active',
         role = 'admin',
         blocked_reason = null,
         blocked_at = null,
         blocked_by = null,
         display_name = case
           when nullif(public.profiles.display_name, '') is not null
             then public.profiles.display_name
           else excluded.display_name
         end,
         email = coalesce(nullif(public.profiles.email, ''), excluded.email),
         name = coalesce(nullif(public.profiles.name, ''), excluded.name);

  insert into public.admin_users (user_id, note)
  values (v_owner, 'administrador único (dono)')
  on conflict (user_id) do nothing;
end $$;

commit;

-- Conferência final: só contagens, sem UID nem e-mail.
select
  (select count(*) from auth.users) as contas_auth,
  (select count(*) from public.profiles) as perfis,
  (select count(*) from public.profiles where role = 'admin') as perfis_admin,
  (select count(*) from public.admin_users) as admin_users,
  (select count(*) from public.profiles
    where account_type is not null and display_name is not null
      and status is not null) as perfis_com_colunas_do_app,
  (select count(*) from pg_policies
    where schemaname = 'public'
      and tablename in ('profiles','events','places','businesses',
                        'business_hours','interests','reports',
                        'moderation_actions','payments','subscriptions'))
    as politicas_rls_reconciliadas;
