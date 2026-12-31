-- Bora, Uruguaiana! — 04: reprodutibilidade + endurecimento
-- ---------------------------------------------------------------------------
-- Aplicar no SQL Editor do Supabase, projeto "Bora Uruguaiana", DEPOIS de
-- rodar 04b-auditoria.sql e reportar os resultados. Pressupõe o
-- administrador único já vinculado em public.admin_users. Transacional e
-- idempotente: se algo falhar, nada muda; rodar de novo não duplica nem
-- apaga. Nenhum dado é apagado. Nenhum segredo neste arquivo.
--
-- Correção 2026-12-31 (achado do navegador): o banco real tem 17 tabelas
-- public, todas com RLS ligado e nenhuma forçado:
--   admin_users, app_settings, business_members, businesses, deals,
--   event_interests, events, favorites, notifications, owner_claims,
--   places, profiles, promo_likes, promos, reports, reviews, submissions.
-- NÃO existe public.admins — administrador é public.admin_users, e este
-- arquivo nunca cria tabela "admins" paralela. Também não existem (neste
-- banco) business_hours, interests, moderation_actions, payments nem
-- subscriptions: versões anteriores exigiam essas tabelas e abortariam;
-- aqui elas são opcionais e só são endurecidas se existirem.
--
-- Correções incorporadas após a aplicação real (2026-12-31, conferência
-- final exatamente a esperada: 17 tabelas com RLS, perfis=1,
-- admin_users=1, escrita_anon=0, anon_em_privadas=0), para o arquivo
-- reproduzir o banco como ficou:
--   a) profiles não tinha is_active: a coluna
--      profiles.is_active boolean not null default true é adicionada e
--      profile_is_active()/is_active_user() leem via to_jsonb, então
--      funcionam com ou sem a coluna (sem ela, vale status='active').
--   b) submissions usa user_id como dono (não submitted_by): a detecção
--      de dono força user_id nessa tabela.
--   c) as views de contagem tinham TRUNCATE para anon: a escrita
--      (insert/update/delete/truncate/references/trigger) é revogada
--      explicitamente das views, mantendo só SELECT anon/authenticated
--      nas três conhecidas.
-- Nota: as partes em supabase/partes-04/ foram conferidas byte a byte
-- contra este arquivo (concatenadas = arquivo inteiro); a divergência
-- relatada na aplicação foi da cópia no navegador, não dos arquivos.
-- Ao editar este arquivo, regenere as partes.
--
-- O que faz:
--   1. Reproduz as correções feitas direto no banco depois do 03:
--      businesses.neighborhood, events.period, events.location_text,
--      grants SELECT authenticated em profiles/reports/businesses/events,
--      SELECT anon em events (RLS só deixa publicado) e
--      notify pgrst, 'reload schema'.
--   2. Reafirma is_admin()/am_i_admin()/is_active_user()/
--      profile_is_active() a partir de admin_users (OU profiles.role =
--      'admin', legado), com gatilho que impede o cliente de se eleger
--      administrador ou mudar o próprio status/tipo/e-mail.
--   3. Remove políticas/grants extras das 17 tabelas reais (e das
--      opcionais, se existirem) e recria só o mínimo:
--        - público (anon) só lê conteúdo publicado/aprovado de
--          businesses/events/places e, se houver coluna status conhecida,
--          deals/promos/reviews (sem colunas sensíveis nem a do dono);
--        - dono/membro/destinatário só acessa o próprio;
--        - administrador acessa tudo;
--        - anon não tem acesso a profiles, reports, notifications,
--          submissions, owner_claims, favorites, event_interests,
--          promo_likes, business_members, app_settings nem admin_users;
--        - ninguém se publica/aprova sozinho nem se elege administrador.
--   4. Decisões para tabelas de semântica não auditada (conservadoras):
--        - app_settings: só administrador lê/escreve pelo cliente. Se um
--          dia houver configuração pública, expor por view/função
--          específica, nunca abrindo a tabela.
--        - business_members: membro lê a própria linha; dono da empresa
--          (businesses.owner_id, se detectável) e administrador leem e
--          escrevem; membro comum não se promove nem convida ninguém.
--        - notifications: destinatário lê, marca como lida (update da
--          própria linha) e apaga a própria; criar notificação é só
--          administrador/servidor, para ninguém forjar aviso em nome do
--          app ou de outra pessoa.
--        - deals/promos/reviews sem coluna status: viram privados do
--          dono/administrador até a auditoria confirmar o vocabulário.
--   5. Views: escrita revogada de todas; SELECT de cliente só nas views
--      de contagem conhecidas (event_interest_counts,
--      place_rating_summary, promo_like_counts). View desconhecida fica
--      sem acesso de cliente até ser auditada (view comum ignora o RLS
--      das tabelas de baixo).
--   6. Funções administrativas antigas de corpo não auditado continuam
--      sem execute para o cliente; funções do app só para authenticated
--      (is_admin/profile_is_active também para anon, pois as políticas
--      de leitura pública as chamam).
--
-- Sobre profiles e o grant de SELECT: authenticated tem SELECT de tabela,
-- mas o RLS só deixa ver a própria linha (administrador vê todas) — ninguém
-- lê o e-mail de outra pessoa. Grant por coluna sem email/role/blocked_*
-- fica como seção opcional comentada no fim: ligá-lo hoje quebraria o
-- insert de perfil do app (POST com return=representation sem ?select=
-- devolve a linha inteira e exige SELECT em todas as colunas).

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- ---------------------------------------------------------------------------
-- 0. Pré-condições mínimas (só o núcleo real; o resto é opcional)
-- ---------------------------------------------------------------------------

do $$
declare
  v_faltando text;
begin
  select string_agg(t, ', ' order by t) into v_faltando
    from unnest(array['profiles','admin_users','businesses','events',
                      'reports']) as t
   where to_regclass('public.' || t) is null;
  if v_faltando is not null then
    raise exception '04 abortado: tabelas do núcleo ausentes (%). Rodar o 04b e reportar.', v_faltando;
  end if;

  if to_regclass('public.admins') is not null then
    raise notice 'public.admins existe neste banco, mas NAO e usada: administrador e public.admin_users. Auditar e remover a paralela a mao, com confirmacao.';
  end if;

  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public'
                    and table_name = 'admin_users'
                    and column_name = 'user_id') then
    raise exception '04 abortado: admin_users sem coluna user_id. Rodar o 04b e reportar.';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 1. Colunas das correções diretas + alinhamento do núcleo (aditivo,
--    guardado por existência da tabela)
-- ---------------------------------------------------------------------------

do $$
begin
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists description text not null default '',
      add column if not exists category text not null default 'comercio',
      add column if not exists address_text text not null default '',
      add column if not exists neighborhood text not null default '',
      add column if not exists instagram_url text,
      add column if not exists status text not null default 'pending',
      add column if not exists reviewed_by uuid references auth.users (id),
      add column if not exists reviewed_at timestamptz,
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.businesses set neighborhood = '' where neighborhood is null;
    update public.businesses set status = 'pending' where status is null;
    update public.businesses set description = '' where description is null;
    update public.businesses set category = 'comercio' where category is null;
    update public.businesses set address_text = '' where address_text is null;
    alter table public.businesses
      alter column neighborhood set default '',
      alter column neighborhood set not null,
      alter column status set default 'pending',
      alter column status set not null;
  end if;

  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists organizer_id uuid references public.profiles (id) on delete cascade,
      add column if not exists business_id uuid,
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
      add column if not exists removed_reason text,
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.events set location_text = '' where location_text is null;
    update public.events set period = 'dia'
     where period is null or period::text not in ('dia', 'noite', 'madrugada');
    update public.events set category = 'cultura'
     where category is null
        or category::text not in ('esporte','jovens','rimas','cursos','cultura','natureza','noite');
    update public.events set status = 'draft'
     where status is null
        or status::text not in ('draft','pending_payment','published','cancelled','removed');
    update public.events set description = '' where description is null;
    update public.events set price_cents = 500 where price_cents is null;
    alter table public.events
      alter column period set default 'dia',
      alter column period set not null,
      alter column location_text set default '',
      alter column location_text set not null,
      alter column status set default 'draft',
      alter column status set not null;
  end if;

  if to_regclass('public.profiles') is not null then
    alter table public.profiles
      add column if not exists account_type text not null default 'pf',
      add column if not exists display_name text not null default '',
      add column if not exists status text not null default 'active',
      add column if not exists is_active boolean not null default true,
      add column if not exists role text not null default 'user',
      add column if not exists blocked_reason text,
      add column if not exists blocked_at timestamptz,
      add column if not exists blocked_by uuid references auth.users (id),
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.profiles set display_name = '' where display_name is null;
    update public.profiles set account_type = 'pf'
     where account_type is null or account_type::text not in ('pf', 'empresa');
    update public.profiles set status = 'active'
     where status is null or status::text not in ('active', 'blocked');
    update public.profiles set role = 'user'
     where role is null or role::text not in ('user', 'admin');
    update public.profiles set is_active = (status = 'active')
     where is_active is null;
    alter table public.profiles
      alter column account_type set default 'pf',
      alter column account_type set not null,
      alter column display_name set default '',
      alter column display_name set not null,
      alter column status set default 'active',
      alter column status set not null,
      alter column is_active set default true,
      alter column is_active set not null,
      alter column role set default 'user',
      alter column role set not null;
  end if;

  if to_regclass('public.reports') is not null then
    alter table public.reports
      add column if not exists details text not null default '',
      add column if not exists status text not null default 'open',
      add column if not exists reviewed_by uuid references auth.users (id),
      add column if not exists reviewed_at timestamptz,
      add column if not exists created_at timestamptz not null default now();
    update public.reports set details = '' where details is null;
    update public.reports set status = 'open' where status is null;
    alter table public.reports
      alter column details set default '',
      alter column details set not null,
      alter column status set default 'open',
      alter column status set not null;
  end if;

  if to_regclass('public.places') is not null then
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
-- ---------------------------------------------------------------------------

do $$
declare
  v_tbl text;
  v_pol record;
  v_col record;
begin
  foreach v_tbl in array array[
    'admin_users','app_settings','business_members','businesses','deals',
    'event_interests','events','favorites','notifications','owner_claims',
    'places','profiles','promo_likes','promos','reports','reviews',
    'submissions',
    'business_hours','interests','moderation_actions','payments',
    'subscriptions'
  ] loop
    if to_regclass('public.' || v_tbl) is null then
      continue;
    end if;
    execute format('alter table public.%I enable row level security', v_tbl);
    for v_pol in
      select policyname from pg_policies
       where schemaname = 'public' and tablename = v_tbl
    loop
      execute format('drop policy %I on public.%I', v_pol.policyname, v_tbl);
    end loop;
    for v_col in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = v_tbl
    loop
      execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                     v_col.column_name, v_tbl);
    end loop;
    execute format('revoke all on table public.%I from public, anon, authenticated', v_tbl);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Núcleo: profiles, businesses, events, places, reports, admin_users
--    (dono detectado entre nomes prováveis; sem dono detectável, escrita
--    fica só com o administrador — nunca abre para todo mundo)
-- ---------------------------------------------------------------------------

do $$
declare
  v_owner text;
  v_organizer text;
  v_reporter text;
  v_owner_cond text;
  v_org_cond text;
  v_rep_cond text;
begin
  select column_name into v_owner from information_schema.columns
   where table_schema = 'public' and table_name = 'businesses'
     and column_name in ('owner_id','user_id','created_by','profile_id')
   order by case column_name when 'owner_id' then 1 when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;
  select column_name into v_organizer from information_schema.columns
   where table_schema = 'public' and table_name = 'events'
     and column_name in ('organizer_id','created_by','user_id','owner_id','profile_id')
   order by case column_name when 'organizer_id' then 1 when 'created_by' then 2
                             when 'user_id' then 3 when 'owner_id' then 4 else 5 end
   limit 1;
  select column_name into v_reporter from information_schema.columns
   where table_schema = 'public' and table_name = 'reports'
     and column_name in ('reporter_id','user_id','created_by','profile_id')
   order by case column_name when 'reporter_id' then 1 when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;

  v_owner_cond := case when v_owner is not null
                       then format('%I::text = auth.uid()::text', v_owner)
                       else 'false' end;
  v_org_cond := case when v_organizer is not null
                     then format('%I::text = auth.uid()::text', v_organizer)
                     else 'false' end;
  v_rep_cond := case when v_reporter is not null
                     then format('%I::text = auth.uid()::text', v_reporter)
                     else 'false' end;

  -- profiles: anon nada; authenticated lê o próprio (admin, todos);
  -- insert só das colunas do app; update só nome/foto que existirem.
  grant select on public.profiles to authenticated;
  grant insert (id, account_type, display_name) on public.profiles to authenticated;
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'profiles'
                and column_name = 'name')
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'profiles'
                    and column_name = 'avatar_url') then
    grant update (display_name, name, avatar_url) on public.profiles to authenticated;
  else
    grant update (display_name) on public.profiles to authenticated;
  end if;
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

  -- businesses: público só aprovada; dono vê as próprias; admin vê todas
  -- (inclusive pendentes, que é a lista do ADM). Dono ativo cria como
  -- pendente e não se aprova: update de não-admin não grava 'approved'.
  grant select on public.businesses to anon, authenticated;
  grant insert, update, delete on public.businesses to authenticated;
  execute format(
    'create policy businesses_read on public.businesses '
    || 'for select to anon, authenticated '
    || 'using (status = ''approved'' or %s or public.is_admin())', v_owner_cond);
  execute format(
    'create policy businesses_insert on public.businesses '
    || 'for insert to authenticated '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status = ''pending''))', v_owner_cond);
  execute format(
    'create policy businesses_update on public.businesses '
    || 'for update to authenticated '
    || 'using (%s or public.is_admin()) '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status <> ''approved''))', v_owner_cond, v_owner_cond);
  execute format(
    'create policy businesses_delete on public.businesses '
    || 'for delete to authenticated '
    || 'using (%s or public.is_admin())', v_owner_cond);

  -- events: anon/authenticated leem só publicado de organizador ativo (ou
  -- curadoria sem organizador); dono vê os próprios; admin vê todos. É
  -- isto que torna seguro o SELECT anon dado direto no banco.
  grant select on public.events to anon, authenticated;
  grant insert, update, delete on public.events to authenticated;
  if v_organizer = 'organizer_id' then
    create policy events_read on public.events
      for select to anon, authenticated
      using (
        (status = 'published' and (organizer_id is null
                                   or public.profile_is_active(organizer_id)))
        or organizer_id = auth.uid()
        or public.is_admin()
      );
  else
    execute format(
      'create policy events_read on public.events '
      || 'for select to anon, authenticated '
      || 'using (status = ''published'' or %s or public.is_admin())', v_org_cond);
  end if;
  execute format(
    'create policy events_insert on public.events '
    || 'for insert to authenticated '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status in (''draft'', ''pending_payment'')))', v_org_cond);
  execute format(
    'create policy events_update on public.events '
    || 'for update to authenticated '
    || 'using (%s or public.is_admin()) '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status <> ''published''))', v_org_cond, v_org_cond);
  execute format(
    'create policy events_delete on public.events '
    || 'for delete to authenticated '
    || 'using (%s or public.is_admin())', v_org_cond);

  -- places: curadoria do administrador; público só publicado/aprovado.
  if to_regclass('public.places') is not null then
    grant select on public.places to anon, authenticated;
    grant insert, update, delete on public.places to authenticated;
    create policy places_read on public.places
      for select to anon, authenticated
      using (status::text in ('published', 'approved') or public.is_admin());
    create policy places_write_admin on public.places
      for insert to authenticated
      with check (public.is_admin());
    create policy places_update_admin on public.places
      for update to authenticated
      using (public.is_admin()) with check (public.is_admin());
    create policy places_delete_admin on public.places
      for delete to authenticated
      using (public.is_admin());
  end if;

  -- reports: anon nada; usuário ativo denuncia e vê as próprias; admin
  -- lê todas e resolve pelas funções admin_* (sem update/delete direto).
  grant select, insert on public.reports to authenticated;
  execute format(
    'create policy reports_insert on public.reports '
    || 'for insert to authenticated '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status = ''open''))', v_rep_cond);
  execute format(
    'create policy reports_read on public.reports '
    || 'for select to authenticated '
    || 'using (%s or public.is_admin())', v_rep_cond);

  -- admin_users: nenhuma política e nenhum grant = cliente sem acesso.
  raise notice 'nucleo endurecido: businesses.dono=%, events.organizador=%, reports.denunciante=%',
    coalesce(v_owner, '(nenhum)'), coalesce(v_organizer, '(nenhum)'),
    coalesce(v_reporter, '(nenhum)');
end $$;

-- Tabelas opcionais de esquemas anteriores, se existirem neste banco:
-- conservador (dono/admin; business_hours público só de empresa aprovada).
do $$
declare
  v_tbl text;
  v_owner text;
  v_cond text;
begin
  foreach v_tbl in array array['interests','moderation_actions','payments',
                               'subscriptions'] loop
    if to_regclass('public.' || v_tbl) is null then
      continue;
    end if;
    select column_name into v_owner from information_schema.columns
     where table_schema = 'public' and table_name = v_tbl
       and column_name in ('user_id','owner_id','created_by','profile_id')
     order by case column_name when 'user_id' then 1 when 'owner_id' then 2
                               when 'created_by' then 3 else 4 end
     limit 1;
    v_cond := case when v_owner is not null and v_tbl <> 'moderation_actions'
                   then format('%I::text = auth.uid()::text', v_owner)
                   else 'false' end;
    execute format('grant select, insert, update, delete on public.%I to authenticated', v_tbl);
    execute format('create policy %I on public.%I for select to authenticated '
                   || 'using (%s or public.is_admin())',
                   v_tbl || '_read_hardened', v_tbl, v_cond);
    execute format('create policy %I on public.%I for insert to authenticated '
                   || 'with check (public.is_admin() or (%s and public.is_active_user()))',
                   v_tbl || '_insert_hardened', v_tbl, v_cond);
    execute format('create policy %I on public.%I for update to authenticated '
                   || 'using (%s or public.is_admin()) '
                   || 'with check (public.is_admin() or %s)',
                   v_tbl || '_update_hardened', v_tbl, v_cond, v_cond);
    execute format('create policy %I on public.%I for delete to authenticated '
                   || 'using (%s or public.is_admin())',
                   v_tbl || '_delete_hardened', v_tbl, v_cond);
  end loop;

  if to_regclass('public.business_hours') is not null then
    grant select on public.business_hours to anon, authenticated;
    grant insert, update, delete on public.business_hours to authenticated;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public'
                  and table_name = 'business_hours'
                  and column_name = 'business_id') then
      create policy business_hours_read on public.business_hours
        for select to anon, authenticated
        using (public.is_admin() or exists (
          select 1 from public.businesses b
           where b.id::text = business_hours.business_id::text
             and b.status = 'approved'));
      create policy business_hours_write on public.business_hours
        for insert to authenticated
        with check (public.is_admin());
      create policy business_hours_update on public.business_hours
        for update to authenticated
        using (public.is_admin()) with check (public.is_admin());
      create policy business_hours_delete on public.business_hours
        for delete to authenticated
        using (public.is_admin());
    else
      create policy business_hours_admin on public.business_hours
        for all to authenticated
        using (public.is_admin()) with check (public.is_admin());
    end if;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 5. Demais tabelas reais: endurecimento defensivo, sem inventar coluna
-- ---------------------------------------------------------------------------
-- deals/promos: público só com status publicado/aprovado (se existir).
-- reviews: idem; sem status, privada do autor/admin. Autor não aprova a
-- própria avaliação. submissions/owner_claims: privadas dono/admin, dono
-- não se aprova; apagar claim é só admin. favorites/event_interests/
-- promo_likes: privadas do dono/admin (contagem pública pelas views).
-- notifications: destinatário lê/atualiza/apaga a própria; criar é só
-- admin/servidor. business_members: membro lê a própria; dono da empresa
-- e admin escrevem. app_settings: só admin.
-- Em deals/promos/reviews o SELECT exclui colunas sensíveis (e, para
-- anon, a do dono): select=* nessas tabelas falha para o cliente,
-- consulta com colunas explícitas continua funcionando.

do $$
declare
  rec record;
  v_relkind "char";
  v_owner_col text;
  v_biz_owner_col text;
  v_has_status boolean;
  v_has_business_id boolean;
  v_owner_cond text;
  v_biz_owner_cond text;
  v_public_cond text;
  v_status_guard text;
  v_read_roles text;
  v_safe_cols text;
  v_safe_cols_anon text;
  v_sensitive constant text :=
    '(email|e_mail|phone|telefone|whatsapp|cpf|cnpj|document|password|senha|token|secret|internal|privad|admin_note|moderation|birth|nascimento|(^|_)ip(_|$))';
begin
  select column_name into v_biz_owner_col from information_schema.columns
   where table_schema = 'public' and table_name = 'businesses'
     and column_name in ('owner_id','user_id','created_by','profile_id')
   order by case column_name when 'owner_id' then 1 when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;

  for rec in
    select * from (values
      ('deals', 'publico'), ('promos', 'publico'), ('reviews', 'avaliacao'),
      ('submissions', 'privado_moderado'), ('owner_claims', 'claim'),
      ('favorites', 'privado'), ('event_interests', 'privado'),
      ('promo_likes', 'privado'), ('notifications', 'destinatario'),
      ('business_members', 'membros'), ('app_settings', 'admin')
    ) as v(tbl, kind)
  loop
    select c.relkind into v_relkind
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = rec.tbl;
    if v_relkind is null then
      raise notice 'tabela % nao existe: nada a endurecer.', rec.tbl;
      continue;
    end if;
    if v_relkind not in ('r', 'p') then
      raise notice 'objeto % nao e tabela (relkind %): pulado, auditar no 04b.', rec.tbl, v_relkind;
      continue;
    end if;

    select c.column_name into v_owner_col
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = rec.tbl
       and c.column_name in ('user_id','owner_id','created_by','author_id',
                             'claimant_id','submitted_by','profile_id',
                             'reporter_id','recipient_id','member_id')
     order by case c.column_name
                when 'recipient_id' then 1 when 'user_id' then 2
                when 'member_id' then 3 when 'owner_id' then 4
                when 'created_by' then 5 when 'author_id' then 6
                when 'claimant_id' then 7 when 'submitted_by' then 8
                when 'profile_id' then 9 else 10 end
     limit 1;

    -- submissions: o dono real é user_id (achado da aplicação); mesmo
    -- que exista submitted_by, ele não manda nas políticas.
    if rec.tbl = 'submissions' and exists (
         select 1 from information_schema.columns c
          where c.table_schema = 'public' and c.table_name = 'submissions'
            and c.column_name = 'user_id') then
      v_owner_col := 'user_id';
    end if;

    v_has_status := exists (select 1 from information_schema.columns c
                             where c.table_schema = 'public'
                               and c.table_name = rec.tbl
                               and c.column_name = 'status');
    v_has_business_id := exists (select 1 from information_schema.columns c
                                  where c.table_schema = 'public'
                                    and c.table_name = rec.tbl
                                    and c.column_name = 'business_id');

    v_owner_cond := case when v_owner_col is not null
                         then format('%I::text = auth.uid()::text', v_owner_col)
                         else 'false' end;

    -- Dono da empresa dona da linha (só business_members com business_id
    -- e businesses com coluna de dono detectável).
    if rec.kind = 'membros' and v_has_business_id
       and v_biz_owner_col is not null then
      v_biz_owner_cond := format(
        'exists (select 1 from public.businesses b '
        || 'where b.id::text = %I.business_id::text '
        || 'and b.%I::text = auth.uid()::text)', rec.tbl, v_biz_owner_col);
    else
      v_biz_owner_cond := 'false';
    end if;

    if rec.kind in ('publico', 'avaliacao') and v_has_status then
      v_public_cond := 'status::text in (''published'',''approved'',''active'',''visible'',''public'')';
      v_read_roles := 'anon, authenticated';
    else
      v_public_cond := 'false';
      v_read_roles := 'authenticated';
    end if;

    if v_has_status and rec.kind in ('publico','avaliacao','privado_moderado','claim') then
      v_status_guard := 'status is null or status::text not in '
        || '(''published'',''approved'',''accepted'',''active'',''visible'',''public'')';
    else
      v_status_guard := 'true';
    end if;

    if rec.kind in ('publico', 'avaliacao') then
      select string_agg(quote_ident(column_name), ', ' order by ordinal_position),
             string_agg(quote_ident(column_name), ', ' order by ordinal_position)
               filter (where column_name is distinct from v_owner_col)
        into v_safe_cols, v_safe_cols_anon
        from information_schema.columns
       where table_schema = 'public' and table_name = rec.tbl
         and column_name !~* v_sensitive;
      if v_safe_cols is not null then
        execute format('grant select (%s) on public.%I to authenticated',
                       v_safe_cols, rec.tbl);
      end if;
      if v_read_roles like 'anon%' and v_safe_cols_anon is not null then
        execute format('grant select (%s) on public.%I to anon',
                       v_safe_cols_anon, rec.tbl);
      end if;
    else
      execute format('grant select on public.%I to authenticated', rec.tbl);
    end if;
    execute format('grant insert, update, delete on public.%I to authenticated', rec.tbl);

    if rec.kind = 'admin' then
      -- app_settings: só administrador, em tudo.
      execute format('create policy %I on public.%I for all to authenticated '
                     || 'using (public.is_admin()) with check (public.is_admin())',
                     rec.tbl || '_admin_only', rec.tbl);
    elsif rec.kind = 'destinatario' then
      -- notifications: destinatário lê/atualiza/apaga a própria; criar é
      -- só administrador/servidor (ninguém forja aviso).
      execute format('create policy %I on public.%I for select to authenticated '
                     || 'using (%s or public.is_admin())',
                     rec.tbl || '_read_hardened', rec.tbl, v_owner_cond);
      execute format('create policy %I on public.%I for insert to authenticated '
                     || 'with check (public.is_admin())',
                     rec.tbl || '_insert_hardened', rec.tbl);
      execute format('create policy %I on public.%I for update to authenticated '
                     || 'using (%s or public.is_admin()) '
                     || 'with check (%s or public.is_admin())',
                     rec.tbl || '_update_hardened', rec.tbl,
                     v_owner_cond, v_owner_cond);
      execute format('create policy %I on public.%I for delete to authenticated '
                     || 'using (%s or public.is_admin())',
                     rec.tbl || '_delete_hardened', rec.tbl, v_owner_cond);
    elsif rec.kind = 'membros' then
      -- business_members: membro lê a própria linha; dono da empresa e
      -- administrador leem/escrevem. Membro comum não se promove.
      execute format('create policy %I on public.%I for select to authenticated '
                     || 'using (%s or %s or public.is_admin())',
                     rec.tbl || '_read_hardened', rec.tbl,
                     v_owner_cond, v_biz_owner_cond);
      execute format('create policy %I on public.%I for insert to authenticated '
                     || 'with check (%s or public.is_admin())',
                     rec.tbl || '_insert_hardened', rec.tbl, v_biz_owner_cond);
      execute format('create policy %I on public.%I for update to authenticated '
                     || 'using (%s or public.is_admin()) '
                     || 'with check (%s or public.is_admin())',
                     rec.tbl || '_update_hardened', rec.tbl,
                     v_biz_owner_cond, v_biz_owner_cond);
      execute format('create policy %I on public.%I for delete to authenticated '
                     || 'using (%s or public.is_admin())',
                     rec.tbl || '_delete_hardened', rec.tbl, v_biz_owner_cond);
    else
      execute format(
        'create policy %I on public.%I for select to %s '
        || 'using (%s or %s or public.is_admin())',
        rec.tbl || '_read_hardened', rec.tbl, v_read_roles,
        v_public_cond, v_owner_cond);
      execute format(
        'create policy %I on public.%I for insert to authenticated '
        || 'with check (public.is_admin() or (%s and public.is_active_user() and (%s)))',
        rec.tbl || '_insert_hardened', rec.tbl, v_owner_cond, v_status_guard);
      execute format(
        'create policy %I on public.%I for update to authenticated '
        || 'using (%s or public.is_admin()) '
        || 'with check (public.is_admin() or (%s and public.is_active_user() and (%s)))',
        rec.tbl || '_update_hardened', rec.tbl,
        v_owner_cond, v_owner_cond, v_status_guard);
      if rec.kind = 'claim' then
        execute format(
          'create policy %I on public.%I for delete to authenticated '
          || 'using (public.is_admin())',
          rec.tbl || '_delete_hardened', rec.tbl);
      else
        execute format(
          'create policy %I on public.%I for delete to authenticated '
          || 'using (%s or public.is_admin())',
          rec.tbl || '_delete_hardened', rec.tbl, v_owner_cond);
      end if;
    end if;

    raise notice 'tabela % endurecida: dono=%, status=%, leitura_publica=%',
      rec.tbl, coalesce(v_owner_col, '(nenhuma coluna de dono conhecida)'),
      v_has_status, (v_public_cond <> 'false');
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 6. Views e funções: cliente não escreve em view; view desconhecida sem
--    acesso de cliente; função administrativa antiga fora do cliente
-- ---------------------------------------------------------------------------

do $$
declare
  v_view record;
  v_col record;
begin
  for v_view in
    select c.relname as nome
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind in ('v', 'm')
  loop
    for v_col in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = v_view.nome
    loop
      execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                     v_col.column_name, v_view.nome);
    end loop;
    execute format('revoke all on table public.%I from public, anon, authenticated',
                   v_view.nome);
    -- Explícito (achado da aplicação: as views de contagem tinham
    -- TRUNCATE para anon): nenhuma escrita de cliente em view.
    execute format('revoke insert, update, delete, truncate, references, trigger '
                   || 'on table public.%I from public, anon, authenticated',
                   v_view.nome);
    if v_view.nome in ('event_interest_counts', 'place_rating_summary',
                       'promo_like_counts') then
      execute format('grant select on public.%I to anon, authenticated', v_view.nome);
    else
      raise notice 'view % desconhecida: sem acesso de cliente ate auditar a definicao (04b Q8).',
        v_view.nome;
    end if;
  end loop;
end $$;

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
    'public.rls_auto_enable()',
    'public.handle_new_user()',
    'public.prepare_profile_insert()',
    'public.protect_business_fields()',
    'public.protect_event_fields()',
    'public.protect_profile_fields()'
  ] loop
    if to_regprocedure(v_sig) is not null then
      execute format('revoke all on function %s from public, anon, authenticated', v_sig);
    end if;
  end loop;

  -- Funções do app, se existirem: ação de ADM só authenticated (confere
  -- is_admin() por dentro); is_admin/profile_is_active também anon,
  -- porque as políticas de leitura pública as chamam.
  foreach v_sig in array array[
    'public.admin_block_user(uuid, text)',
    'public.admin_unblock_user(uuid)',
    'public.admin_review_business(uuid, text)',
    'public.admin_remove_event(uuid, text)',
    'public.admin_review_report(uuid, text)',
    'public.am_i_admin()',
    'public.is_active_user()'
  ] loop
    if to_regprocedure(v_sig) is not null then
      execute format('revoke all on function %s from public, anon', v_sig);
      execute format('grant execute on function %s to authenticated', v_sig);
    else
      raise notice 'funcao do app % nao existe neste banco: nada a conceder.', v_sig;
    end if;
  end loop;
end $$;

revoke all on function public.is_admin() from public;
revoke all on function public.profile_is_active(uuid) from public;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.profile_is_active(uuid) to anon, authenticated;
revoke all on function public.am_i_admin() from public, anon;
grant execute on function public.am_i_admin() to authenticated;
revoke all on function public.is_active_user() from public, anon;
grant execute on function public.is_active_user() to authenticated;

-- ---------------------------------------------------------------------------
-- 7. PostgREST: recarregar o cache de esquema (entregue no commit)
-- ---------------------------------------------------------------------------

notify pgrst, 'reload schema';

commit;

-- ---------------------------------------------------------------------------
-- 8. OPCIONAL, COMENTADO — só depois de ajustar o app (ver cabeçalho)
-- ---------------------------------------------------------------------------
-- Grant por coluna em profiles, sem email/role/blocked_*/updated_at:
--   revoke select on public.profiles from authenticated;
--   grant select (id, account_type, display_name, status, created_at)
--     on public.profiles to authenticated;
--   notify pgrst, 'reload schema';
-- Pré-requisitos: POST de perfil com ?select=id,account_type,display_name,
-- status; nenhum select=* em profiles no cliente.
--
-- Privilégios padrão para objetos futuros (conferir a Q13 do 04b antes):
--   alter default privileges for role postgres in schema public
--     revoke all on tables from anon, authenticated;
--   alter default privileges for role postgres in schema public
--     revoke all on sequences from anon, authenticated;
--   alter default privileges for role postgres in schema public
--     revoke execute on functions from public, anon, authenticated;

-- Conferência final: uma linha, só contagens/booleanos, sem dado pessoal.
-- Esperado: colunas_diretas_ok=true, profiles_is_active_ok=true,
-- admins_paralela_existe=false, anon_em_privadas=0,
-- anon_select_businesses_events=2, authenticated_select_nucleo=4,
-- tabelas_reais_com_rls = tabelas_reais_existentes (17 neste banco),
-- escrita_anon=0, escrita_anon_views=0.
select
  (exists (select 1 from information_schema.columns
            where table_schema = 'public' and table_name = 'businesses'
              and column_name = 'neighborhood')
   and exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'events'
                  and column_name in ('period', 'location_text')
                group by table_name having count(*) = 2))
    as colunas_diretas_ok,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles'
             and column_name = 'is_active' and data_type = 'boolean'
             and is_nullable = 'NO')
    as profiles_is_active_ok,
  (to_regclass('public.admins') is not null) as admins_paralela_existe,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and table_name in ('profiles','reports','notifications','submissions',
                         'owner_claims','favorites','event_interests',
                         'promo_likes','business_members','app_settings',
                         'admin_users'))
    as anon_em_privadas,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee = 'anon'
      and privilege_type = 'SELECT'
      and table_name in ('businesses', 'events'))
    as anon_select_businesses_events,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee = 'authenticated'
      and privilege_type = 'SELECT'
      and table_name in ('profiles', 'reports', 'businesses', 'events'))
    as authenticated_select_nucleo,
  (select count(*) from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and c.relname in ('admin_users','app_settings','business_members',
                        'businesses','deals','event_interests','events',
                        'favorites','notifications','owner_claims','places',
                        'profiles','promo_likes','promos','reports',
                        'reviews','submissions'))
    as tabelas_reais_existentes,
  (select count(*) from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and c.relrowsecurity
      and c.relname in ('admin_users','app_settings','business_members',
                        'businesses','deals','event_interests','events',
                        'favorites','notifications','owner_claims','places',
                        'profiles','promo_likes','promos','reports',
                        'reviews','submissions'))
    as tabelas_reais_com_rls,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')
      and table_name in ('admin_users','app_settings','business_members',
                         'businesses','deals','event_interests','events',
                         'favorites','notifications','owner_claims','places',
                         'profiles','promo_likes','promos','reports',
                         'reviews','submissions'))
    as escrita_anon,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE',
                             'REFERENCES', 'TRIGGER')
      and table_name in ('event_interest_counts', 'place_rating_summary',
                         'promo_like_counts'))
    as escrita_anon_views;
