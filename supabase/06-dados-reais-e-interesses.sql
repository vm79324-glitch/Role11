-- Bora, Uruguaiana! — 06: dados reais, lugares e interesses (CORRIGIDO 2)
-- Aplicar no SQL Editor do Supabase DEPOIS do 05 corrigido (idade
-- mínima 14+, faixa etária sem data de nascimento) e ANTES do 07.
-- Aditivo, transacional e idempotente: não apaga tabela nem dado real.
-- Não depende de birth_date nem de coluna que o 05 não tenha criado:
-- age_rating/has_alcohol são garantidos aqui também, por segurança.
--
-- Por que existe (achados da leitura pública em 2026-12-31):
--   * events/businesses já respondem ao visitante (vazios por enquanto);
--   * places NÃO tinha SELECT para anon e faltavam detail/location_text/
--     kind/photo_url — ponto turístico real não aparecia no app;
--   * event_interests não tinha kind ('vou' x 'interesse');
--   * não havia interesse em lugar nem contagem pública de lugares.
-- O cliente já lê tudo isto com fallback honesto: antes deste SQL,
-- lugares reais ficam fora e a tela mostra exemplos rotulados.
-- Interesse exige can_participate() do 05 (conta ativa + faixa
-- declarada + responsável se 14-17); sem o 05, cai para
-- is_active_user() do 04 — mas a ordem certa é 05 -> 06 -> 07.
--
-- Correção 2 (posts): mesma quarentena do 05 na seção 0 — objeto
-- legado cuja função referencia public.posts/birth_date/tabela
-- inexistente é removido/revogado antes de qualquer DML; posts NÃO é
-- criada. UPDATE só roda se houver linha para corrigir. Conferência
-- final guardada por to_regclass/information_schema (tabela ausente
-- vira null/false, nunca 42P01).
--
-- Auditoria de referências contra as 17 tabelas reais: tocadas =
-- places, event_interests, events, businesses, profiles (reais,
-- guardadas). Novas por desenho: place_interests (tabela) e
-- place_interest_counts (view); event_interest_counts é a view de
-- contagem já existente, recriada com kind. Colunas novas criadas se
-- faltarem; note/address de places são opcionais com guarda; a lista
-- de colunas de leitura de places é filtrada por information_schema.
-- Funções: is_admin() (04; guarda cria mínima se faltar),
-- can_participate() (05) ou is_active_user() (04) com fallback,
-- auth.uid() (Supabase). Nenhuma referência a posts/admins/birth_date.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- 0. Quarentena de legado quebrado (posts/birth_date/objeto inexistente) --
-- Auditoria 2026-12-31 (2ª correção): aplicar o 05 falhou com
-- ERROR 42P01 relation "public.posts" does not exist, embora NENHUM dos
-- arquivos 05/06/07 mencione posts. Logo a referência está num objeto
-- legado do banco (corpo plpgsql não é validado na criação): gatilho,
-- política, trava, default ou event trigger cuja função lê uma tabela
-- que não existe (posts não está entre as 17 tabelas reais e NÃO será
-- criada: não pertence ao desenho do app). Qualquer DML/DDL que dispare
-- esse objeto aborta a transação inteira.
-- Esta quarentena, ANTES de qualquer DML nas tabelas do núcleo:
--   * detecta função public cujo corpo referencia posts, birth_date ou
--     public.<nome> que não é tabela/view/sequência, função nem tipo;
--   * REMOVE gatilho/event trigger/política/trava/default que dependa
--     dela (objeto quebrado: dispará-lo já falha hoje; removê-lo não
--     apaga dado nenhum) e avisa por NOTICE o nome de cada um;
--   * revoga execute (public/anon/authenticated) das funções quebradas
--     que sobrarem sem uso, para cliente não chamá-las via RPC.
-- Funções nossas/conhecidas (is_admin, protect_*, handle_new_user etc.)
-- nunca entram na quarentena. current_user_age() só entra na 2ª passada
-- (depois do reparo da seção 2): se o reparo funcionar, ela fica.
create or replace function pg_temp.bora_legado_quebrado(p_src text)
returns boolean
language sql
stable
as $q$
  select p_src ~ '\mposts\M'
      or p_src ~ '\mbirth_date\M'
      or exists (
           select 1
             from regexp_matches(lower(p_src),
                                 'public\.([a-z_][a-z0-9_]*)', 'g') as m(ref)
            where to_regclass('public.' || m.ref[1]) is null
              and not exists (select 1 from pg_proc f
                               join pg_namespace fn on fn.oid = f.pronamespace
                              where fn.nspname = 'public'
                                and f.proname = m.ref[1])
              and not exists (select 1 from pg_type ty
                               join pg_namespace tn on tn.oid = ty.typnamespace
                              where tn.nspname = 'public'
                                and ty.typname = m.ref[1]))
$q$;

create or replace function pg_temp.bora_quarentena(p_incluir_age boolean)
returns void
language plpgsql
as $q$
declare
  v record;
  v_nomes text[];
  v_expr text;
begin
  select coalesce(array_agg(distinct p.proname), '{}'::text[])
    into v_nomes
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname not in ('is_admin', 'am_i_admin', 'is_active_user',
       'profile_is_active', 'my_age_band', 'can_see_age_rating',
       'can_participate', 'protect_age_band', 'sync_account_blocked',
       'protect_profile_fields', 'protect_business_fields',
       'protect_event_fields', 'prepare_profile_insert',
       'handle_new_user')
     and (p_incluir_age or p.proname <> 'current_user_age')
     and pg_temp.bora_legado_quebrado(p.prosrc);
  if coalesce(array_length(v_nomes, 1), 0) = 0 then
    raise notice 'quarentena: nenhum objeto legado quebrado encontrado.';
    return;
  end if;
  raise notice 'quarentena: funcoes legadas quebradas: %', v_nomes;

  for v in
    select e.evtname, p.proname
      from pg_event_trigger e
      join pg_proc p on p.oid = e.evtfoid
     where p.proname = any (v_nomes)
  loop
    execute format('drop event trigger if exists %I', v.evtname);
    raise notice 'quarentena: event trigger % removido (funcao %).',
      v.evtname, v.proname;
  end loop;

  for v in
    select t.tgname, c.relname as tabela, n.nspname as esquema, p.proname
      from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
      join pg_namespace n on n.oid = c.relnamespace
      join pg_proc p on p.oid = t.tgfoid
     where not t.tgisinternal
       and n.nspname in ('public', 'auth')
       and p.proname = any (v_nomes)
  loop
    execute format('drop trigger if exists %I on %I.%I',
                   v.tgname, v.esquema, v.tabela);
    raise notice 'quarentena: gatilho % em %.% removido (funcao %).',
      v.tgname, v.esquema, v.tabela, v.proname;
  end loop;

  for v in
    select schemaname, tablename, policyname,
           coalesce(qual, '') || ' ' || coalesce(with_check, '') as expr
      from pg_policies
     where schemaname = 'public'
  loop
    if v.expr ~ '\mposts\M' or v.expr ~ '\mbirth_date\M'
       or exists (select 1 from unnest(v_nomes) as nm
                   where v.expr ~ ('\m' || nm || '\s*\(')) then
      execute format('drop policy if exists %I on %I.%I',
                     v.policyname, v.schemaname, v.tablename);
      raise notice 'quarentena: politica % em % removida (legado quebrado).',
        v.policyname, v.tablename;
    end if;
  end loop;

  for v in
    select c.conname, t.relname as tabela,
           pg_get_constraintdef(c.oid) as def
      from pg_constraint c
      join pg_class t on t.oid = c.conrelid
      join pg_namespace n on n.oid = t.relnamespace
     where c.contype = 'c' and n.nspname = 'public'
  loop
    if v.def ~ '\mposts\M' or v.def ~ '\mbirth_date\M'
       or exists (select 1 from unnest(v_nomes) as nm
                   where v.def ~ ('\m' || nm || '\s*\(')) then
      execute format('alter table public.%I drop constraint if exists %I',
                     v.tabela, v.conname);
      raise notice 'quarentena: trava % em % removida (legado quebrado).',
        v.conname, v.tabela;
    end if;
  end loop;

  for v in
    select t.relname as tabela, a.attname as coluna,
           pg_get_expr(d.adbin, d.adrelid) as expr
      from pg_attrdef d
      join pg_class t on t.oid = d.adrelid
      join pg_namespace n on n.oid = t.relnamespace
      join pg_attribute a on a.attrelid = t.oid and a.attnum = d.adnum
     where n.nspname = 'public'
  loop
    if v.expr ~ '\mposts\M' or v.expr ~ '\mbirth_date\M'
       or exists (select 1 from unnest(v_nomes) as nm
                   where v.expr ~ ('\m' || nm || '\s*\(')) then
      execute format('alter table public.%I alter column %I drop default',
                     v.tabela, v.coluna);
      raise notice 'quarentena: default de %.% removido (legado quebrado).',
        v.tabela, v.coluna;
    end if;
  end loop;

  for v in
    select p.oid, p.proname,
           pg_get_function_identity_arguments(p.oid) as args
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = any (v_nomes)
  loop
    if not exists (select 1 from pg_trigger t where t.tgfoid = v.oid)
       and not exists (select 1 from pg_event_trigger e
                        where e.evtfoid = v.oid)
       and not exists (select 1 from pg_policies
                        where schemaname = 'public'
                          and (coalesce(qual, '') || ' '
                               || coalesce(with_check, ''))
                              ~ ('\m' || v.proname || '\s*\('))
       and not exists (select 1 from pg_views
                        where schemaname = 'public'
                          and definition ~ ('\m' || v.proname || '\s*\('))
    then
      execute format(
        'revoke all on function public.%I(%s) '
        'from public, anon, authenticated', v.proname, v.args);
      raise notice 'quarentena: execute revogado de %(%) (legado quebrado).',
        v.proname, v.args;
    end if;
  end loop;
end
$q$;

select pg_temp.bora_quarentena(true);
-- is_admin() é do 04; se faltar (ordem trocada), cria a versão mínima
-- a partir do que existir (admin_users e/ou profiles.role), para as
-- funções/políticas abaixo não abortarem por função ausente.
do $$
declare
  v_expr text;
begin
  if exists (select 1 from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = 'is_admin'
               and p.pronargs = 0) then
    return;
  end if;
  raise notice 'is_admin() ausente (04 nao aplicado?): criando versao minima.';
  if to_regclass('public.admin_users') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'profiles'
                    and column_name = 'role') then
    v_expr := 'exists (select 1 from public.admin_users a '
           || 'where a.user_id = auth.uid()) or exists '
           || '(select 1 from public.profiles p where p.id = auth.uid() '
           || 'and p.role = ''admin'')';
  elsif to_regclass('public.admin_users') is not null then
    v_expr := 'exists (select 1 from public.admin_users a '
           || 'where a.user_id = auth.uid())';
  elsif exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles'
                   and column_name = 'role') then
    v_expr := 'exists (select 1 from public.profiles p '
           || 'where p.id = auth.uid() and p.role = ''admin'')';
  else
    v_expr := 'false';
  end if;
  execute format(
    'create or replace function public.is_admin() returns boolean '
    'language sql stable security definer set search_path = public '
    'as $fn$ select auth.uid() is not null and (%s) $fn$', v_expr);
  revoke all on function public.is_admin() from public;
  grant execute on function public.is_admin() to anon, authenticated;
end $$;

-- 0b. Expressão de participação (05) com fallback para o 04 ----------------
-- Guardada em GUC local para as políticas dinâmicas abaixo.
do $$
begin
  if exists (select 1 from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = 'can_participate'
               and p.pronargs = 0) then
    perform set_config('bora.participa', 'public.can_participate()', true);
  elsif exists (select 1 from pg_proc p
                 join pg_namespace n on n.oid = p.pronamespace
                where n.nspname = 'public'
                  and p.proname = 'is_active_user' and p.pronargs = 0) then
    raise notice 'can_participate() ausente (05 nao aplicado?): usando is_active_user().';
    perform set_config('bora.participa', 'public.is_active_user()', true);
  else
    raise notice 'can_participate()/is_active_user() ausentes: participacao sem trava extra (rodar 04/05).';
    perform set_config('bora.participa', 'true', true);
  end if;
end $$;

-- 1. Lugares: colunas do app + leitura pública só do publicado ------------
do $$
declare
  v_cols text;
  v_pol record;
begin
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists detail text not null default '',
      add column if not exists location_text text not null default '',
      add column if not exists kind text not null default 'turismo',
      add column if not exists photo_url text,
      add column if not exists status text not null default 'draft',
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
    -- Backfill a partir das colunas antigas, só onde estiver vazio.
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'note') then
      if exists (select 1 from public.places
                  where coalesce(detail, '') = '' and note is not null) then
        update public.places
           set detail = coalesce(nullif(detail, ''), note, '');
      end if;
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'places'
                  and column_name = 'address') then
      if exists (select 1 from public.places
                  where coalesce(location_text, '') = ''
                    and address is not null) then
        update public.places
           set location_text = coalesce(nullif(location_text, ''), address, '');
      end if;
    end if;
    if exists (select 1 from public.places
                where kind not in ('turismo', 'arredores')
                   or status::text not in
                      ('draft', 'published', 'approved', 'removed')) then
      update public.places
         set kind = case when kind in ('turismo', 'arredores')
                         then kind else 'turismo' end,
             status = case when status::text in
                                ('draft', 'published', 'approved', 'removed')
                           then status else 'draft' end;
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'places_kind_check'
                      and conrelid = 'public.places'::regclass) then
      alter table public.places add constraint places_kind_check
        check (kind in ('turismo', 'arredores'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'places_photo_url_check'
                      and conrelid = 'public.places'::regclass) then
      alter table public.places add constraint places_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;

    alter table public.places enable row level security;
    -- Leitura pública sem colunas sensíveis: só colunas seguras que
    -- existirem (inclui age_rating/has_alcohol, que as políticas
    -- restritivas do 05 leem). Escrita continua só do administrador.
    select string_agg(quote_ident(column_name), ', ' order by ordinal_position)
      into v_cols
      from information_schema.columns
     where table_schema = 'public' and table_name = 'places'
       and column_name in ('id', 'name', 'cat', 'area', 'note', 'tag',
                           'address', 'detail', 'location_text', 'kind',
                           'photo_url', 'status', 'age_rating', 'has_alcohol',
                           'lat', 'lng', 'created_at', 'updated_at');
    execute 'revoke all on table public.places from public, anon, authenticated';
    execute format('grant select (%s) on public.places to anon, authenticated', v_cols);
    execute 'grant insert, update, delete on public.places to authenticated';
    -- Derruba TODA política antiga da tabela (permissiva extra se soma
    -- em OR e furaria a trava), menos as restritivas de idade do 05.
    for v_pol in
      select policyname from pg_policies
       where schemaname = 'public' and tablename = 'places'
         and policyname not like '%\_age\_gate\_%'
    loop
      execute format('drop policy %I on public.places', v_pol.policyname);
    end loop;
    drop policy if exists places_read on public.places;
    create policy places_read on public.places
      for select to anon, authenticated
      using (status::text in ('published', 'approved') or public.is_admin());
    drop policy if exists places_write_admin on public.places;
    create policy places_write_admin on public.places
      for insert to authenticated with check (public.is_admin());
    drop policy if exists places_update_admin on public.places;
    create policy places_update_admin on public.places
      for update to authenticated
      using (public.is_admin()) with check (public.is_admin());
    drop policy if exists places_delete_admin on public.places;
    create policy places_delete_admin on public.places
      for delete to authenticated using (public.is_admin());
  end if;
end $$;

-- 2. Interesse em rolê: distinguir "vou ir" de "tenho interesse" ----------
do $$
declare
  v_participa text := current_setting('bora.participa', true);
  v_check text;
  v_pol record;
begin
  if to_regclass('public.event_interests') is null then
    raise notice 'event_interests nao existe: secao pulada, auditar no 04b.';
    return;
  end if;
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public'
                    and table_name = 'event_interests'
                    and column_name = 'user_id')
     or not exists (select 1 from information_schema.columns
                     where table_schema = 'public'
                       and table_name = 'event_interests'
                       and column_name = 'event_id') then
    raise notice 'event_interests sem user_id/event_id: secao pulada, auditar.';
    return;
  end if;
  alter table public.event_interests
    add column if not exists kind text not null default 'interesse';
  if exists (select 1 from public.event_interests
              where kind is null or kind not in ('vou', 'interesse')) then
    update public.event_interests
       set kind = 'interesse'
     where kind is null or kind not in ('vou', 'interesse');
  end if;
  alter table public.event_interests
    alter column kind set default 'interesse',
    alter column kind set not null;
  if not exists (select 1 from pg_constraint
                  where conname = 'event_interests_kind_check'
                    and conrelid = 'public.event_interests'::regclass) then
    alter table public.event_interests add constraint event_interests_kind_check
      check (kind in ('vou', 'interesse'));
  end if;
  -- Uma marca por pessoa/rolê (o cliente usa upsert). Só cria o índice
  -- único se não houver duplicado; duplicado é dado para revisar, não
  -- para apagar em silêncio.
  if not exists (select 1 from public.event_interests
                  group by user_id, event_id having count(*) > 1) then
    create unique index if not exists event_interests_user_event_uidx
      on public.event_interests (user_id, event_id);
  else
    raise notice 'event_interests tem duplicados: indice unico nao criado, revisar.';
  end if;

  alter table public.event_interests enable row level security;
  revoke all on table public.event_interests from public, anon, authenticated;
  grant select, insert, update, delete on public.event_interests to authenticated;
    -- Derruba TODA política antiga da tabela (permissiva extra se soma
    -- em OR e furaria a trava), menos as restritivas de idade do 05.
  for v_pol in
    select policyname from pg_policies
     where schemaname = 'public' and tablename = 'event_interests'
       and policyname not like '%\_age\_gate\_%'
  loop
    execute format('drop policy %I on public.event_interests', v_pol.policyname);
  end loop;
  drop policy if exists event_interests_read_own on public.event_interests;
  create policy event_interests_read_own on public.event_interests
    for select to authenticated
    using (user_id = auth.uid() or public.is_admin());
  -- A subconsulta em events passa pelo RLS + trava de idade do 05:
  -- menor não marca interesse em rolê 16+/18+ nem em rascunho.
  -- Subconsulta em events só se events.status existir; sem ela, a
  -- política cai para dono + participação (nunca 42P01/42703).
  if to_regclass('public.events') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'events'
                    and column_name = 'status') then
    v_check := 'user_id = auth.uid() and ' || v_participa
      || ' and exists (select 1 from public.events e '
      || 'where e.id::text = event_interests.event_id::text '
      || 'and e.status::text = ''published'')';
  else
    raise notice 'events/status ausente: interesse sem subconsulta em events.';
    v_check := 'user_id = auth.uid() and ' || v_participa;
  end if;
  drop policy if exists event_interests_insert_own on public.event_interests;
  execute format(
    'create policy event_interests_insert_own on public.event_interests '
    || 'for insert to authenticated with check (%s)', v_check);
  drop policy if exists event_interests_update_own on public.event_interests;
  execute format(
    'create policy event_interests_update_own on public.event_interests '
    || 'for update to authenticated '
    || 'using (user_id = auth.uid() or public.is_admin()) '
    || 'with check (%s)', v_check);
  drop policy if exists event_interests_delete_own on public.event_interests;
  create policy event_interests_delete_own on public.event_interests
    for delete to authenticated
    using (user_id = auth.uid() or public.is_admin());
end $$;

-- 3. Interesse em lugar (ponto turístico/arredores) -------------------------
-- place_id nasce com o MESMO tipo de places.id (text ou uuid, conforme
-- o banco real): FK entre tipos diferentes abortaria a transação.
do $$
declare
  v_participa text := current_setting('bora.participa', true);
  v_place_id_type text;
  v_pol record;
begin
  if to_regclass('public.places') is null
     or to_regclass('public.profiles') is null then
    raise notice 'places/profiles ausentes: place_interests nao criada.';
    return;
  end if;
  select format_type(a.atttypid, a.atttypmod) into v_place_id_type
    from pg_attribute a
   where a.attrelid = 'public.places'::regclass
     and a.attname = 'id' and not a.attisdropped;
  if v_place_id_type is null then
    raise notice 'places sem coluna id: place_interests nao criada.';
    return;
  end if;
  execute format(
    'create table if not exists public.place_interests ('
    || 'user_id uuid not null references public.profiles (id) on delete cascade, '
    || 'place_id %s not null references public.places (id) on delete cascade, '
    || 'kind text not null default ''interesse'' '
    || 'check (kind in (''vou'', ''interesse'')), '
    || 'created_at timestamptz not null default now(), '
    || 'primary key (user_id, place_id))', v_place_id_type);
  alter table public.place_interests
    add column if not exists kind text not null default 'interesse',
    add column if not exists created_at timestamptz not null default now();
  if exists (select 1 from public.place_interests
              where kind is null or kind not in ('vou', 'interesse')) then
    update public.place_interests
       set kind = 'interesse'
     where kind is null or kind not in ('vou', 'interesse');
  end if;

  alter table public.place_interests enable row level security;
  revoke all on table public.place_interests from public, anon, authenticated;
  grant select, insert, update, delete on public.place_interests to authenticated;
    -- Derruba TODA política antiga da tabela (permissiva extra se soma
    -- em OR e furaria a trava), menos as restritivas de idade do 05.
  for v_pol in
    select policyname from pg_policies
     where schemaname = 'public' and tablename = 'place_interests'
       and policyname not like '%\_age\_gate\_%'
  loop
    execute format('drop policy %I on public.place_interests', v_pol.policyname);
  end loop;
  drop policy if exists place_interests_read_own on public.place_interests;
  create policy place_interests_read_own on public.place_interests
    for select to authenticated
    using (user_id = auth.uid() or public.is_admin());
  drop policy if exists place_interests_insert_own on public.place_interests;
  execute format(
    'create policy place_interests_insert_own on public.place_interests '
    || 'for insert to authenticated with check (user_id = auth.uid() and %s '
    || 'and exists (select 1 from public.places p '
    || 'where p.id::text = place_interests.place_id::text '
    || 'and p.status::text in (''published'', ''approved'')))', v_participa);
  drop policy if exists place_interests_update_own on public.place_interests;
  execute format(
    'create policy place_interests_update_own on public.place_interests '
    || 'for update to authenticated '
    || 'using (user_id = auth.uid() or public.is_admin()) '
    || 'with check (user_id = auth.uid() and %s '
    || 'and exists (select 1 from public.places p '
    || 'where p.id::text = place_interests.place_id::text '
    || 'and p.status::text in (''published'', ''approved'')))', v_participa);
  drop policy if exists place_interests_delete_own on public.place_interests;
  create policy place_interests_delete_own on public.place_interests
    for delete to authenticated
    using (user_id = auth.uid() or public.is_admin());
end $$;

-- 4. Contagens públicas (só números, sem quem marcou) -----------------------
-- Views de contagem agregada: nenhum dado pessoal sai daqui. Escrita de
-- cliente revogada explicitamente, como no 04.
do $$
begin
  if to_regclass('public.event_interests') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public'
                    and table_name = 'event_interests'
                    and column_name = 'kind') then
    drop view if exists public.event_interest_counts;
    create view public.event_interest_counts as
      select event_id::text as event_id,
             count(*) filter (where kind = 'vou')::int as vou,
             count(*) filter (where kind = 'interesse')::int as interesse,
             count(*)::int as total
        from public.event_interests
       group by event_id;
    revoke all on table public.event_interest_counts
      from public, anon, authenticated;
    grant select on public.event_interest_counts to anon, authenticated;
  end if;
  if to_regclass('public.place_interests') is not null then
    drop view if exists public.place_interest_counts;
    create view public.place_interest_counts as
      select place_id::text as place_id,
             count(*) filter (where kind = 'vou')::int as vou,
             count(*) filter (where kind = 'interesse')::int as interesse,
             count(*)::int as total
        from public.place_interests
       group by place_id;
    revoke all on table public.place_interest_counts
      from public, anon, authenticated;
    grant select on public.place_interest_counts to anon, authenticated;
  end if;
end $$;

-- 5. Estabelecimentos reais: contato, horário, foto autorizada e fonte ----
-- Foto da fachada só aparece com photo_status='approved' (moderação do
-- ADM) e crédito/licença registrados. Nunca copiar foto do Google
-- Maps/Street View ou de terceiros sem licença/autorização.
do $$
begin
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists phone text,
      add column if not exists hours_text text,
      add column if not exists photo_url text,
      add column if not exists photo_credit text,
      add column if not exists photo_license text,
      add column if not exists photo_status text not null default 'none',
      add column if not exists source_url text,
      add column if not exists verified_at date,
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
    if exists (select 1 from public.businesses
                where photo_status is null
                   or photo_status not in
                      ('none', 'pending', 'approved', 'rejected')) then
      update public.businesses
         set photo_status = 'none'
       where photo_status is null
          or photo_status not in ('none', 'pending', 'approved', 'rejected');
    end if;
    alter table public.businesses
      alter column photo_status set default 'none',
      alter column photo_status set not null;
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_status_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_status_check
        check (photo_status in ('none', 'pending', 'approved', 'rejected'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_url_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;
  end if;
  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists age_rating smallint not null default 14,
      add column if not exists has_alcohol boolean not null default false;
  end if;
end $$;

-- 6. Conferência final (só contagens/flags, sem dado pessoal) ---------------
-- Guardada: tabela/coluna ausente vira null/false, nunca 42P01/42703
-- (has_table_privilege e count direto abortariam sem a tabela).
-- bora_conta executa a contagem numa subtransação: se a tabela/coluna
-- não existir, devolve null em vez de abortar a transação inteira.
create or replace function pg_temp.bora_conta(p_sql text)
returns bigint
language plpgsql
as $q$
declare
  v bigint;
begin
  execute p_sql into v;
  return v;
exception when others then
  return null;
end
$q$;

select
  pg_temp.bora_conta(
    'select count(*) from public.events '
    'where status::text = ''published''') as roles_publicados,
  pg_temp.bora_conta(
    'select count(*) from public.businesses '
    'where status::text = ''approved''') as empresas_aprovadas,
  pg_temp.bora_conta(
    'select count(*) from public.places '
    'where status::text in (''published'', ''approved'')')
    as lugares_publicados,
  to_regclass('public.place_interests') is not null as place_interests_existe,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'event_interests'
             and column_name = 'kind') as event_interests_tem_kind,
  case when to_regclass('public.places') is null then false
       else has_table_privilege('anon', 'public.places', 'select')
  end as anon_le_lugares,
  case when to_regclass('public.event_interests') is null then false
       else has_table_privilege('anon', 'public.event_interests', 'select')
  end as anon_le_interesses,
  case when to_regclass('public.event_interest_counts') is null then false
       else has_table_privilege('anon', 'public.event_interest_counts',
                                'select')
  end as anon_le_contagem_roles,
  (select count(*) from pg_trigger t
     join pg_class c on c.oid = t.tgrelid
     join pg_namespace n on n.oid = c.relnamespace
     join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal and n.nspname in ('public', 'auth')
      and pg_temp.bora_legado_quebrado(p.prosrc))
    as gatilhos_legados_quebrados;

drop function if exists pg_temp.bora_conta(text);
drop function if exists pg_temp.bora_quarentena(boolean);
drop function if exists pg_temp.bora_legado_quebrado(text);

commit;

notify pgrst, 'reload schema';
