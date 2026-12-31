    alter table public.places
      add column if not exists status text not null default 'draft',
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.places set status = 'draft' where status is null;
    alter table public.places
      alter column status set default 'draft',
      alter column status set not null;
  end if;
end $$;

-- Travas de vocabulário que faltarem (sem duplicar existentes). A de
-- neighborhood só entra se os dados atuais já couberem em 80 caracteres.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'events_period_check'
                   and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_period_check
      check (period in ('dia', 'noite', 'madrugada'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'events_status_check'
                   and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_status_check
      check (status in ('draft','pending_payment','published','cancelled','removed'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'profiles_account_type_check'
                   and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_account_type_check
      check (account_type in ('pf', 'empresa'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'profiles_status_check'
                   and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_status_check
      check (status in ('active', 'blocked'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'profiles_role_check'
                   and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_role_check
      check (role in ('user', 'admin'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'businesses_neighborhood_check'
                   and conrelid = 'public.businesses'::regclass) then
    if exists (select 1 from public.businesses
                where char_length(neighborhood) > 80) then
      raise notice 'businesses.neighborhood tem valor com mais de 80 caracteres: trava nao aplicada, revisar dado existente.';
    else
      alter table public.businesses add constraint businesses_neighborhood_check
        check (char_length(neighborhood) <= 80);
    end if;
  end if;
end $$;

create index if not exists idx_events_public on public.events (status, starts_at);
create index if not exists idx_businesses_public on public.businesses (status);
create index if not exists idx_reports_open on public.reports (status, created_at);

-- ---------------------------------------------------------------------------
-- 2. Funções de apoio: administrador é admin_users (nunca "admins")
-- ---------------------------------------------------------------------------

create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = public
as $$
  select auth.uid() is not null and (
    exists (select 1 from public.admin_users a where a.user_id = auth.uid())
    or exists (select 1 from public.profiles p
                where p.id = auth.uid() and p.role = 'admin')
  );
$$;

create or replace function public.am_i_admin()
returns boolean
language sql stable security definer set search_path = public
as $$ select public.is_admin(); $$;

-- Leitura via to_jsonb: profiles pode não ter is_active (banco anterior
-- à aplicação do 04). Sem a coluna, is_active cai para status='active';
-- com a coluna, os dois precisam concordar (bloqueado nunca é ativo).
create or replace function public.is_active_user()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.profiles p
                  where p.id = auth.uid()
                    and p.status = 'active'
                    and coalesce((to_jsonb(p) ->> 'is_active')::boolean,
                                 true));
$$;

create or replace function public.profile_is_active(p_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select p_id is not null and exists (
    select 1 from public.profiles p
     where p.id = p_id
       and p.status = 'active'
       and coalesce((to_jsonb(p) ->> 'is_active')::boolean, true));
$$;

-- Ninguém se elege administrador nem muda o próprio status/tipo/e-mail
-- pelo cliente. Só administrador (ou SQL Editor/service role, sem
-- auth.uid()) altera esses campos; insert do cliente nasce user/active.
create or replace function public.protect_profile_fields()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if auth.uid() is not null and not public.is_admin() then
      new.role := 'user';
      new.status := 'active';
      new.is_active := true;
      new.blocked_reason := null;
      new.blocked_at := null;
      new.blocked_by := null;
    end if;
    return new;
  end if;
  new.updated_at := now();
  if auth.uid() is not null and not public.is_admin() then
    new.id := old.id;
    new.role := old.role;
    new.status := old.status;
    new.is_active := old.is_active;
    new.account_type := old.account_type;
    new.blocked_reason := old.blocked_reason;
    new.blocked_at := old.blocked_at;
    new.blocked_by := old.blocked_by;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'profiles'
                  and column_name = 'email') then
      -- email é coluna antiga opcional; a atribuição dinâmica fica no
      -- gatilho do 03 quando ela existe. Aqui o grant de update já não
      -- inclui email, então o cliente nem consegue tentar.
      null;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_profile on public.profiles;
create trigger protect_profile
  before insert or update on public.profiles
  for each row execute function public.protect_profile_fields();

-- ---------------------------------------------------------------------------
-- 3. Limpeza: derruba políticas e grants de cliente das 17 tabelas reais
--    (e das opcionais, se existirem) antes de recriar o mínimo. Política
--    permissiva extra se soma (OR) às boas; grant por coluna sobrevive a
--    "revoke all on table" — por isso os dois níveis são revogados.
