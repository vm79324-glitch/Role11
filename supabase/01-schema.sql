-- Bora, Uruguaiana! — esquema inicial Supabase/Postgres
-- Aplicar no SQL Editor do projeto Supabase DEPOIS de criar o projeto.
-- Princípio: RLS ligado em tudo, deny-by-default. Sem política = sem acesso.
-- Nenhum segredo neste arquivo. O administrador NÃO é definido aqui nem no
-- cliente: ele é vinculado depois, por UID, em 02-primeiro-admin.sql.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Tabelas
-- ---------------------------------------------------------------------------

-- Perfil público mínimo. O e-mail fica só em auth.users (nunca copiado para
-- cá), para não vazar dado pessoal em leitura pública.
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  account_type text not null default 'pf'
    check (account_type in ('pf', 'empresa')),
  display_name text not null default ''
    check (char_length(display_name) between 0 and 60),
  status text not null default 'active'
    check (status in ('active', 'blocked')),
  blocked_reason text check (blocked_reason is null or char_length(blocked_reason) <= 300),
  blocked_at timestamptz,
  blocked_by uuid references auth.users (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Quem é administrador. Tabela sem nenhuma política para anon/authenticated:
-- cliente nenhum lê nem escreve aqui. Só SQL Editor/service role e as
-- funções security definer abaixo enxergam esta tabela.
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
  closes_next_day boolean not null default false, -- ex.: 18h às 3h da manhã seguinte
  unique (business_id, weekday, opens_at)
);

create table if not exists public.places (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 100),
  detail text not null default '' check (char_length(detail) <= 500),
  location_text text not null default '' check (char_length(location_text) <= 160),
  kind text not null default 'turismo' check (kind in ('turismo', 'arredores')),
  photo_url text check (photo_url is null or photo_url ~ '^https://'),
  status text not null default 'draft' check (status in ('draft', 'published', 'removed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  organizer_id uuid not null references public.profiles (id) on delete cascade,
  business_id uuid references public.businesses (id) on delete set null,
  title text not null check (char_length(title) between 3 and 80),
  description text not null default '' check (char_length(description) <= 800),
  category text not null
    check (category in ('esporte','jovens','rimas','cursos','cultura','natureza','noite')),
  period text not null check (period in ('dia', 'noite', 'madrugada')),
  location_text text not null check (char_length(location_text) between 3 and 120),
  starts_at timestamptz not null,
  ends_at timestamptz check (ends_at is null or ends_at > starts_at),
  -- Ciclo: draft -> pending_payment -> published; ADM pode remover.
  status text not null default 'draft'
    check (status in ('draft', 'pending_payment', 'published', 'cancelled', 'removed')),
  price_cents integer not null default 500 check (price_cents >= 0), -- R$ 5
  published_at timestamptz,
  removed_by uuid references auth.users (id),
  removed_reason text check (removed_reason is null or char_length(removed_reason) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.interests (
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_id uuid references public.events (id) on delete cascade,
  place_id uuid references public.places (id) on delete cascade,
  kind text not null check (kind in ('vou', 'interesse')),
  created_at timestamptz not null default now(),
  check ((event_id is null) <> (place_id is null)),
  unique (user_id, event_id),
  unique (user_id, place_id)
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

-- Estrutura futura de pagamento: cliente nunca escreve aqui. Só o provedor
-- (via função de servidor/webhook com service role) grava e confirma.
create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_id uuid references public.events (id) on delete set null,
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

create index if not exists idx_events_public
  on public.events (status, starts_at);
create index if not exists idx_businesses_public
  on public.businesses (status);
create index if not exists idx_reports_open
  on public.reports (status, created_at);
create index if not exists idx_interests_event on public.interests (event_id);
create index if not exists idx_interests_place on public.interests (place_id);

-- ---------------------------------------------------------------------------
-- Funções de apoio (security definer, search_path travado)
-- ---------------------------------------------------------------------------

create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.admin_users where user_id = auth.uid()
  );
$$;

create or replace function public.is_active_user()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and status = 'active'
  );
$$;

-- Cria o perfil no primeiro login (Google). Metadado do cliente é tratado
-- como não confiável: tipo só pf/empresa, nome cortado, status sempre active.
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, account_type, display_name)
  values (
    new.id,
    case when new.raw_user_meta_data ->> 'account_type' = 'empresa'
         then 'empresa' else 'pf' end,
    left(coalesce(new.raw_user_meta_data ->> 'display_name',
                  new.raw_user_meta_data ->> 'full_name', ''), 60)
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Usuário comum nunca muda o próprio status/bloqueio nem o tipo de conta
-- depois de criado. Só ADM (ou SQL Editor/service role, sem auth.uid()).
create or replace function public.protect_profile_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  new.updated_at = now();
  if auth.uid() is not null and not public.is_admin() then
    new.status = old.status;
    new.blocked_reason = old.blocked_reason;
    new.blocked_at = old.blocked_at;
    new.blocked_by = old.blocked_by;
    new.account_type = old.account_type;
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
  new.updated_at = now();
  if auth.uid() is not null and not public.is_admin() then
    new.owner_id = old.owner_id;
    new.status = old.status;
    new.reviewed_by = old.reviewed_by;
    new.reviewed_at = old.reviewed_at;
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
  new.updated_at = now();
  if auth.uid() is not null and not public.is_admin() then
    new.organizer_id = old.organizer_id;
    new.price_cents = old.price_cents;
    new.removed_by = old.removed_by;
    new.removed_reason = old.removed_reason;
    if new.status = 'published' and old.status <> 'published' then
      new.status = old.status; -- publicação é do servidor/ADM, nunca do cliente
    end if;
    if old.status = 'removed' then
      new.status = 'removed'; -- removido pelo ADM não volta pelo cliente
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
-- Ações do administrador (todas conferem is_admin() no servidor e auditam)
-- ---------------------------------------------------------------------------

create or replace function public.admin_block_user(p_user uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  if p_user = auth.uid() then raise exception 'administrador não bloqueia a si mesmo'; end if;
  update public.profiles
     set status = 'blocked', blocked_reason = left(p_reason, 300),
         blocked_at = now(), blocked_by = auth.uid()
   where id = p_user;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'block_user', 'profile', p_user, left(p_reason, 300));
end;
$$;

create or replace function public.admin_unblock_user(p_user uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  update public.profiles
     set status = 'active', blocked_reason = null, blocked_at = null, blocked_by = null
   where id = p_user;
  insert into public.moderation_actions (admin_id, action, target_type, target_id)
  values (auth.uid(), 'unblock_user', 'profile', p_user);
end;
$$;

create or replace function public.admin_review_business(p_business uuid, p_status text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  if p_status not in ('approved', 'rejected', 'suspended', 'pending') then
    raise exception 'status inválido';
  end if;
  update public.businesses
     set status = p_status, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_business;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'review_business', 'business', p_business, p_status);
end;
$$;

create or replace function public.admin_remove_event(p_event uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  update public.events
     set status = 'removed', removed_by = auth.uid(),
         removed_reason = left(p_reason, 300)
   where id = p_event;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'remove_event', 'event', p_event, left(p_reason, 300));
end;
$$;

create or replace function public.admin_review_report(p_report uuid, p_status text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  if p_status not in ('reviewing', 'resolved', 'dismissed', 'open') then
    raise exception 'status inválido';
  end if;
  update public.reports
     set status = p_status, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_report;
  insert into public.moderation_actions (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'review_report', 'report', p_report, p_status);
end;
$$;

-- O cliente pergunta ao servidor "sou admin?" — a resposta vem da tabela
-- protegida, nunca de um e-mail digitado ou de uma variável no aparelho.
create or replace function public.am_i_admin()
returns boolean
language sql stable security definer set search_path = public
as $$ select public.is_admin(); $$;

revoke all on function public.admin_block_user(uuid, text) from public;
revoke all on function public.admin_unblock_user(uuid) from public;
revoke all on function public.admin_review_business(uuid, text) from public;
revoke all on function public.admin_remove_event(uuid, text) from public;
revoke all on function public.admin_review_report(uuid, text) from public;
grant execute on function public.admin_block_user(uuid, text) to authenticated;
grant execute on function public.admin_unblock_user(uuid) to authenticated;
grant execute on function public.admin_review_business(uuid, text) to authenticated;
grant execute on function public.admin_remove_event(uuid, text) to authenticated;
grant execute on function public.admin_review_report(uuid, text) to authenticated;
grant execute on function public.am_i_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- RLS: ligar em tudo e conceder o mínimo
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

revoke all on all tables in schema public from anon, authenticated;
grant select on public.profiles, public.businesses, public.business_hours,
  public.places, public.events to anon, authenticated;
grant update on public.profiles to authenticated;
grant insert, update, delete on public.businesses, public.business_hours,
  public.events, public.interests to authenticated;
grant select on public.interests, public.reports, public.payments,
  public.subscriptions to authenticated;
grant insert on public.reports to authenticated;
-- admin_users e moderation_actions: nenhuma concessão ao cliente.
-- Leitura da auditoria pelo ADM é feita pela política abaixo + grant mínimo:
grant select on public.moderation_actions to authenticated;

-- profiles: nome/tipo são públicos (sem e-mail); dono edita o próprio nome;
-- ADM lê todos para moderar. Bloqueado continua lendo o público, mas as
-- políticas de escrita abaixo exigem is_active_user().
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles
  for select to anon, authenticated using (true);

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());

-- businesses: público só aprovada; dono vê as próprias; ADM vê todas.
drop policy if exists businesses_read on public.businesses;
create policy businesses_read on public.businesses
  for select to anon, authenticated
  using (status = 'approved' or owner_id = auth.uid() or public.is_admin());

drop policy if exists businesses_insert on public.businesses;
create policy businesses_insert on public.businesses
  for insert to authenticated
  with check (
    owner_id = auth.uid()
    and public.is_active_user()
    and status = 'pending'
    and exists (select 1 from public.profiles p
                where p.id = auth.uid() and p.account_type = 'empresa')
  );

drop policy if exists businesses_update on public.businesses;
create policy businesses_update on public.businesses
  for update to authenticated
  using ((owner_id = auth.uid() and public.is_active_user()) or public.is_admin())
  with check ((owner_id = auth.uid() and public.is_active_user()) or public.is_admin());

drop policy if exists businesses_delete on public.businesses;
create policy businesses_delete on public.businesses
  for delete to authenticated
  using (owner_id = auth.uid() or public.is_admin());

drop policy if exists business_hours_read on public.business_hours;
create policy business_hours_read on public.business_hours
  for select to anon, authenticated
  using (exists (select 1 from public.businesses b
                 where b.id = business_id
                   and (b.status = 'approved' or b.owner_id = auth.uid()
                        or public.is_admin())));

drop policy if exists business_hours_write on public.business_hours;
create policy business_hours_write on public.business_hours
  for all to authenticated
  using (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid() and public.is_active_user()))
  with check (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid() and public.is_active_user()));

-- places: curadoria do ADM; público só publicado.
drop policy if exists places_read on public.places;
create policy places_read on public.places
  for select to anon, authenticated
  using (status = 'published' or public.is_admin());

-- events: público só publicado e de organizador não bloqueado; dono vê os
-- próprios; ADM vê todos. Criar exige conta ativa (bloqueado não publica).
drop policy if exists events_read on public.events;
create policy events_read on public.events
  for select to anon, authenticated
  using (
    (status = 'published' and exists (
       select 1 from public.profiles p
       where p.id = organizer_id and p.status = 'active'))
    or organizer_id = auth.uid()
    or public.is_admin()
  );

drop policy if exists events_insert on public.events;
create policy events_insert on public.events
  for insert to authenticated
  with check (
    organizer_id = auth.uid()
    and public.is_active_user()
    and status in ('draft', 'pending_payment')
  );

drop policy if exists events_update on public.events;
create policy events_update on public.events
  for update to authenticated
  using ((organizer_id = auth.uid() and public.is_active_user()) or public.is_admin())
  with check ((organizer_id = auth.uid() and public.is_active_user()) or public.is_admin());

drop policy if exists events_delete on public.events;
create policy events_delete on public.events
  for delete to authenticated
  using (organizer_id = auth.uid() or public.is_admin());

-- interests: cada um só as próprias marcações; contagem pública pela view.
drop policy if exists interests_read_own on public.interests;
create policy interests_read_own on public.interests
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists interests_insert on public.interests;
create policy interests_insert on public.interests
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user());

drop policy if exists interests_update on public.interests;
create policy interests_update on public.interests
  for update to authenticated
  using (user_id = auth.uid() and public.is_active_user())
  with check (user_id = auth.uid() and public.is_active_user());

drop policy if exists interests_delete on public.interests;
create policy interests_delete on public.interests
  for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- reports: usuário ativo denuncia e vê as próprias; só ADM lê todas e
-- resolve (pelas funções admin_*). Sem update/delete para o cliente.
drop policy if exists reports_insert on public.reports;
create policy reports_insert on public.reports
  for insert to authenticated
  with check (reporter_id = auth.uid() and public.is_active_user() and status = 'open');

drop policy if exists reports_read on public.reports;
create policy reports_read on public.reports
  for select to authenticated
  using (reporter_id = auth.uid() or public.is_admin());

-- auditoria: só ADM lê; escrita só pelas funções admin_*.
drop policy if exists moderation_read_admin on public.moderation_actions;
create policy moderation_read_admin on public.moderation_actions
  for select to authenticated
  using (public.is_admin());

-- pagamentos/assinaturas: dono lê os próprios; ADM lê tudo; escrita só
-- servidor (service role ignora RLS). Cliente nunca confirma pagamento.
drop policy if exists payments_read on public.payments;
create policy payments_read on public.payments
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists subscriptions_read on public.subscriptions;
create policy subscriptions_read on public.subscriptions
  for select to authenticated
  using (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid()));

-- Contagens públicas sem expor quem marcou.
create or replace view public.event_interest_counts as
select e.id as event_id,
       count(i.user_id) filter (where i.kind = 'vou') as vou_count,
       count(i.user_id) filter (where i.kind = 'interesse') as interesse_count
from public.events e
left join public.interests i on i.event_id = e.id
where e.status = 'published'
group by e.id;

create or replace view public.place_interest_counts as
select p.id as place_id,
       count(i.user_id) filter (where i.kind = 'vou') as vou_count,
       count(i.user_id) filter (where i.kind = 'interesse') as interesse_count
from public.places p
left join public.interests i on i.place_id = p.id
where p.status = 'published'
group by p.id;

grant select on public.event_interest_counts, public.place_interest_counts
  to anon, authenticated;
