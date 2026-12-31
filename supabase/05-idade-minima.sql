-- Bora, Uruguaiana! — 05: idade mínima 14 anos (CORRIGIDO 2)
-- Aplicar no SQL Editor do Supabase DEPOIS do 04 (endurecimento, já
-- aplicado e conferido) e ANTES do 06. Aditivo, transacional e
-- idempotente: não apaga tabela nem dado; rodar de novo não duplica.
--
-- Correção da falha ao aplicar a versão anterior
-- (ERROR 42703: column p.birth_date does not exist, em
-- public.current_user_age()): existe no banco uma função legada
-- current_user_age() que lê profiles.birth_date, coluna que NÃO existe
-- e NÃO será criada. Decisão de privacidade do dono: guardar SÓ a faixa
-- etária, sem data de nascimento. Este arquivo, nesta ordem:
--   1. cria as colunas que faltam (age_band, guardian_ack_at,
--      age_declared_at, account_blocked, age_rating, has_alcohol);
--   2. REPARA current_user_age() para responder pela faixa etária
--      ('14-17' -> 14, '18+' -> 18, sem faixa -> null), antes de
--      qualquer UPDATE/constraint que possa disparar gatilho/política
--      legada que a chame;
--   3. normaliza dados existentes e só então põe as travas;
--   4. funções/policies/gatilhos por faixa.
-- birth_date nunca é criada nem lida aqui.
--
-- Correção 2 (falha seguinte): ERROR 42P01 relation "public.posts"
-- does not exist. Nenhum arquivo 05/06/07 menciona posts; a referência
-- está num objeto legado do banco (gatilho/política/trava/default/
-- event trigger com corpo plpgsql não validado). posts NÃO será criada
-- (não está entre as 17 tabelas reais nem no desenho do app: sem feed
-- de posts, sem chat em grupo). A seção 0 põe esse legado em
-- quarentena antes de qualquer DML, e a seção 2b repete a quarentena
-- depois do reparo de current_user_age(). UPDATE de normalização só
-- roda se houver linha para corrigir (não dispara gatilho à toa).
--
-- Auditoria de referências deste arquivo contra as 17 tabelas reais
-- (admin_users, app_settings, business_members, businesses, deals,
-- event_interests, events, favorites, notifications, owner_claims,
-- places, profiles, promo_likes, promos, reports, reviews,
-- submissions): tabelas tocadas = profiles, events, businesses,
-- places (todas reais, guardadas por to_regclass; profiles ausente
-- aborta com aviso). Colunas: criadas aqui se faltarem
-- (age_band/guardian_ack_at/age_declared_at/account_blocked/
-- account_type/status/is_active; age_rating/has_alcohol) ou opcionais
-- com guarda information_schema (events.period, businesses.category).
-- Funções: auth.uid() (Supabase), is_admin() (04), current_user_age()
-- legada opcional reparada se existir; as demais são criadas aqui.
--
-- Desenho (minimização, LGPD art. 14 + Lei 15.211/2025 ECA Digital):
--   * profiles.age_band guarda SÓ a faixa ('14-17' ou '18+'). Menor de
--     14 não tem faixa válida: não cria conta (barreira no cliente e
--     vocabulário fechado aqui).
--   * profiles.guardian_ack_at: ciência do responsável, obrigatória
--     para '14-17' participar (marcar interesse/publicar).
--   * profiles.account_blocked: espelho de status='blocked'/
--     is_active=false, mantido por gatilho nos dois sentidos, para
--     código legado que lê essa coluna. A fonte de verdade continua
--     sendo status/is_active (04); o cliente não escreve nela.
--   * events/businesses/places.age_rating: 0=Livre, 14, 16, 18.
--     Bebida alcoólica (has_alcohol), período madrugada e empresa da
--     categoria bar_noite forçam 18.
--   * Leitura: políticas RESTRICTIVE somam-se às permissivas do 04.
--     Anônimo e '14-17' só leem age_rating <= 14; '18+' lê tudo;
--     administrador lê tudo. Sem faixa declarada = mais protetivo.
--   * Escrita: ninguém cria/edita conteúdo acima da própria faixa;
--     participar exige faixa declarada (+ responsável, se 14-17).
--   * Ninguém se promove de '14-17' para '18+' sozinho (gatilho): a
--     troca exige administrador, até existir verificação confiável.
--   * Empresa: conta 'empresa' exige age_band = '18+' (gatilho).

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

select pg_temp.bora_quarentena(false);

-- 1. Colunas que faltam (só DDL; nenhum UPDATE ainda) ----------------------
do $$
begin
  if to_regclass('public.profiles') is null then
    raise exception '05 abortado: public.profiles nao existe. Rodar o 04b e reportar.';
  end if;
  alter table public.profiles
    add column if not exists account_type text not null default 'pf',
    add column if not exists status text not null default 'active',
    add column if not exists is_active boolean not null default true,
    add column if not exists age_band text,
    add column if not exists guardian_ack_at timestamptz,
    add column if not exists age_declared_at timestamptz,
    add column if not exists account_blocked boolean not null default false;
  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists age_rating smallint not null default 14,
      add column if not exists has_alcohol boolean not null default false;
  end if;
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
  end if;
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
  end if;
end $$;

-- 2. Reparo da função legada current_user_age() ----------------------------
-- Se ela existir (qualquer sobrecarga em public), o corpo passa a ler
-- SÓ profiles.age_band. Tipo de retorno e argumentos são preservados
-- (CREATE OR REPLACE não muda assinatura); os grants existentes também
-- são preservados, para não quebrar política legada que a chame como
-- anon/authenticated. Sem faixa declarada, devolve null/false: nunca
-- inventa idade. Se não existir, nada é criado com esse nome.
do $$
declare
  v_fn record;
  v_uid text;
  v_expr text;
begin
  for v_fn in
    select p.oid,
           pg_get_function_identity_arguments(p.oid) as args,
           p.pronargs as nargs,
           format_type(p.prorettype, null) as rettype
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = 'current_user_age'
  loop
    if v_fn.nargs = 0 then
      v_uid := 'auth.uid()';
    elsif v_fn.nargs = 1 then
      v_uid := '(select p2.id from public.profiles p2 where p2.id::text = $1::text)';
    else
      raise notice 'current_user_age(%) com % argumentos: nao reparada, auditar a mao.',
        v_fn.args, v_fn.nargs;
      continue;
    end if;
    if v_fn.rettype in ('smallint', 'integer', 'bigint', 'numeric',
                         'real', 'double precision') then
      v_expr := 'case p.age_band when ''18+'' then 18 '
             || 'when ''14-17'' then 14 else null end';
    elsif v_fn.rettype in ('text', 'character varying', 'character') then
      v_expr := 'p.age_band';
    elsif v_fn.rettype = 'boolean' then
      v_expr := 'coalesce(p.age_band = ''18+'', false)';
    else
      raise notice 'current_user_age(%) retorna %: nao reparada, auditar a mao.',
        v_fn.args, v_fn.rettype;
      continue;
    end if;
    execute format(
      'create or replace function public.current_user_age(%s) '
      || 'returns %s language sql stable security definer '
      || 'set search_path = public as $fn$ '
      || 'select %s from public.profiles p where p.id = %s '
      || '$fn$',
      v_fn.args, v_fn.rettype, v_expr, v_uid);
    raise notice 'current_user_age(%) reparada: agora le so age_band.', v_fn.args;
  end loop;
end $$;

-- 2b. Quarentena, 2ª passada: agora incluindo current_user_age() se o
-- reparo não a tiver curado (sobrecarga exótica). Se curou, ela fica.
select pg_temp.bora_quarentena(true);

-- 3. Normalização dos dados existentes (antes das travas) ------------------
-- Valores fora do vocabulário viram o padrão mais protetivo; conteúdo
-- com bebida/madrugada/bar vira 18+. Nenhuma linha é apagada.
do $$
begin
  -- UPDATE só se houver linha para corrigir: não dispara gatilho
  -- legado (nem o nosso) à toa, e tabela vazia é pulada em silêncio.
  if exists (select 1 from public.profiles
              where age_band is not null
                and age_band not in ('14-17', '18+')) then
    update public.profiles set age_band = null
     where age_band is not null and age_band not in ('14-17', '18+');
  end if;
  -- Bloqueio legado (account_blocked) manda no status; e vice-versa.
  if exists (select 1 from public.profiles
              where account_blocked and status <> 'blocked') then
    update public.profiles
       set status = 'blocked', is_active = false
     where account_blocked and status <> 'blocked';
  end if;
  if exists (select 1 from public.profiles
              where account_blocked is distinct from
                    (status = 'blocked'
                     or not coalesce(is_active, true))) then
    update public.profiles
       set account_blocked = (status = 'blocked'
                              or not coalesce(is_active, true))
     where account_blocked is distinct from
           (status = 'blocked' or not coalesce(is_active, true));
  end if;
  alter table public.profiles
    alter column account_blocked set default false,
    alter column account_blocked set not null;

  if to_regclass('public.events') is not null then
    if exists (select 1 from public.events where has_alcohol is null) then
      update public.events set has_alcohol = false where has_alcohol is null;
    end if;
    if exists (select 1 from public.events
                where age_rating is null
                   or age_rating not in (0, 14, 16, 18)) then
      update public.events set age_rating = 14
       where age_rating is null or age_rating not in (0, 14, 16, 18);
    end if;
    if exists (select 1 from public.events
                where has_alcohol and age_rating <> 18) then
      update public.events set age_rating = 18 where has_alcohol;
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'events'
                  and column_name = 'period') then
      if exists (select 1 from public.events
                  where period = 'madrugada' and age_rating <> 18) then
        update public.events set age_rating = 18 where period = 'madrugada';
      end if;
    end if;
    alter table public.events
      alter column age_rating set default 14,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
  if to_regclass('public.businesses') is not null then
    if exists (select 1 from public.businesses
                where has_alcohol is null) then
      update public.businesses set has_alcohol = false
       where has_alcohol is null;
    end if;
    if exists (select 1 from public.businesses
                where age_rating is null
                   or age_rating not in (0, 14, 16, 18)) then
      update public.businesses set age_rating = 14
       where age_rating is null or age_rating not in (0, 14, 16, 18);
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'businesses'
                  and column_name = 'category') then
      if exists (select 1 from public.businesses
                  where category = 'bar_noite'
                    and (not has_alcohol or age_rating <> 18)) then
        update public.businesses
           set has_alcohol = true, age_rating = 18
         where category = 'bar_noite';
      end if;
    end if;
    if exists (select 1 from public.businesses
                where has_alcohol and age_rating <> 18) then
      update public.businesses set age_rating = 18 where has_alcohol;
    end if;
    alter table public.businesses
      alter column age_rating set default 0,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
  if to_regclass('public.places') is not null then
    if exists (select 1 from public.places where has_alcohol is null) then
      update public.places set has_alcohol = false where has_alcohol is null;
    end if;
    if exists (select 1 from public.places
                where age_rating is null
                   or age_rating not in (0, 14, 16, 18)) then
      update public.places set age_rating = 14
       where age_rating is null or age_rating not in (0, 14, 16, 18);
    end if;
    if exists (select 1 from public.places
                where has_alcohol and age_rating <> 18) then
      update public.places set age_rating = 18 where has_alcohol;
    end if;
    alter table public.places
      alter column age_rating set default 0,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
end $$;

-- 4. Travas de vocabulário --------------------------------------------------
do $$
declare
  v record;
begin
  for v in
    select * from (values
      ('profiles',   'profiles_age_band_check',
       'age_band is null or age_band in (''14-17'', ''18+'')'),
      ('events',     'events_age_rating_check',
       'age_rating in (0, 14, 16, 18)'),
      ('businesses', 'businesses_age_rating_check',
       'age_rating in (0, 14, 16, 18)'),
      ('places',     'places_age_rating_check',
       'age_rating in (0, 14, 16, 18)'),
      ('events',     'events_alcohol_age_check',
       'not has_alcohol or age_rating = 18'),
      ('businesses', 'businesses_alcohol_age_check',
       'not has_alcohol or age_rating = 18'),
      ('places',     'places_alcohol_age_check',
       'not has_alcohol or age_rating = 18')
    ) as t(tabela, trava, regra)
  loop
    if to_regclass('public.' || v.tabela) is not null
       and not exists (select 1 from pg_constraint
                        where conname = v.trava
                          and conrelid = ('public.' || v.tabela)::regclass) then
      execute format('alter table public.%I add constraint %I check (%s)',
                     v.tabela, v.trava, v.regra);
    end if;
  end loop;
  if to_regclass('public.events') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'events'
                    and column_name = 'period')
     and not exists (select 1 from pg_constraint
                      where conname = 'events_madrugada_age_check'
                        and conrelid = 'public.events'::regclass) then
    alter table public.events
      add constraint events_madrugada_age_check
      check (period <> 'madrugada' or age_rating = 18);
  end if;
end $$;

-- 5. Funções de faixa -------------------------------------------------------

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

create or replace function public.my_age_band()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select p.age_band from public.profiles p where p.id = auth.uid()
$$;

create or replace function public.can_see_age_rating(p_rating smallint)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(p_rating, 14) <= 14
      or public.my_age_band() = '18+'
      or public.is_admin()
$$;

-- Participar (marcar interesse, publicar) exige conta ativa, faixa
-- declarada e, para 14-17, ciência do responsável registrada.
create or replace function public.can_participate()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_admin() or exists (
    select 1 from public.profiles p
     where p.id = auth.uid()
       and p.status = 'active'
       and coalesce(p.is_active, true)
       and not coalesce(p.account_blocked, false)
       and (p.age_band = '18+'
            or (p.age_band = '14-17' and p.guardian_ack_at is not null)))
$$;

revoke execute on function public.my_age_band() from public;
revoke execute on function public.can_see_age_rating(smallint) from public;
revoke execute on function public.can_participate() from public;
grant execute on function public.my_age_band() to anon, authenticated;
grant execute on function public.can_see_age_rating(smallint)
  to anon, authenticated;
grant execute on function public.can_participate() to authenticated;

-- 6. Políticas restritivas por idade ---------------------------------------
-- RESTRICTIVE: somam-se (AND) às políticas permissivas do 04, sem
-- recriá-las. Leitura por faixa; escrita só até a própria faixa e só
-- participando (administrador passa por can_see/can_participate).
do $$
declare
  v_tbl text;
begin
  foreach v_tbl in array array['events', 'businesses', 'places'] loop
    if to_regclass('public.' || v_tbl) is not null then
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_anon', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to anon using (age_rating <= 14)',
        v_tbl || '_age_gate_anon', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_auth', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to authenticated using (public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_auth', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_insert', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for insert '
        'to authenticated with check (public.can_participate() '
        'and public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_insert', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_update', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for update '
        'to authenticated using (public.can_see_age_rating(age_rating)) '
        'with check (public.can_participate() '
        'and public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_update', v_tbl);
    end if;
  end loop;
end $$;

-- 7. Gatilhos de proteção ---------------------------------------------------
create or replace function public.protect_age_band()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Empresa só com 18+.
  if new.account_type = 'empresa' and coalesce(new.age_band, '') <> '18+' then
    raise exception 'Conta de empresa exige faixa etária 18+.'
      using errcode = 'check_violation';
  end if;
  if tg_op = 'INSERT' then
    if new.age_band is not null and new.age_declared_at is null then
      new.age_declared_at := now();
    end if;
    return new;
  end if;
  -- Adolescente não se promove a 18+ sozinho; só o administrador corrige.
  if old.age_band = '14-17' and new.age_band = '18+'
     and not public.is_admin() then
    raise exception 'Troca de faixa etária de adolescente exige o administrador.'
      using errcode = 'check_violation';
  end if;
  if new.age_band is distinct from old.age_band then
    new.age_declared_at := now();
  end if;
  return new;
end $$;

-- Espelho account_blocked <-> status/is_active. Nome zz_ de propósito:
-- gatilhos BEFORE disparam em ordem alfabética, então este roda DEPOIS
-- de protect_age_band/protect_profile (04) e espelha o estado final —
-- inclusive bloqueio/desbloqueio pelas funções admin_* do 03, que só
-- mexem em status.
create or replace function public.sync_account_blocked()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE'
     and new.account_blocked is distinct from old.account_blocked
     and new.status is not distinct from old.status
     and new.is_active is not distinct from old.is_active then
    -- Mudou só o espelho (código legado): ele manda no status.
    new.status := case when new.account_blocked then 'blocked' else 'active' end;
    new.is_active := not new.account_blocked;
  else
    new.account_blocked :=
      (new.status = 'blocked' or not coalesce(new.is_active, true));
  end if;
  return new;
end $$;

do $$
begin
  drop trigger if exists protect_age_band on public.profiles;
  create trigger protect_age_band
    before insert or update on public.profiles
    for each row execute function public.protect_age_band();
  drop trigger if exists zz_sync_account_blocked on public.profiles;
  create trigger zz_sync_account_blocked
    before insert or update on public.profiles
    for each row execute function public.sync_account_blocked();
  -- Cliente declara a própria faixa e a ciência do responsável;
  -- age_declared_at/account_blocked/status nunca pelo cliente.
  grant insert (age_band, guardian_ack_at) on public.profiles to authenticated;
  grant update (age_band, guardian_ack_at) on public.profiles to authenticated;
end $$;

-- 8. Conferência final (só contagens/flags, sem dado pessoal) ---------------
-- Esperado: birth_date_existe=false, account_blocked_existe=true,
-- tabelas_com_age_rating=3, current_user_age_sem_birth_date=true
-- (ou a função não existe), funcoes_legadas_com_birth_date=0,
-- gatilhos_legados_quebrados=0, politicas_com_posts=0.
-- funcoes_legadas_quebradas pode ser > 0 (revogadas, sem uso).
select
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles'
             and column_name = 'birth_date') as birth_date_existe,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles'
             and column_name = 'account_blocked') as account_blocked_existe,
  (select count(*) from information_schema.columns
    where table_schema = 'public' and column_name = 'age_rating'
      and table_name in ('events', 'businesses', 'places'))
    as tabelas_com_age_rating,
  not exists (select 1 from pg_proc p
               join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public'
                and p.proname = 'current_user_age'
                and p.prosrc ilike '%birth_date%')
    as current_user_age_sem_birth_date,
  (select count(*) from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prosrc ilike '%birth_date%')
    as funcoes_legadas_com_birth_date,
  (select count(*) from public.profiles where age_band = '14-17')
    as perfis_14_17,
  (select count(*) from public.profiles where age_band = '18+')
    as perfis_18_mais,
  (select count(*) from public.profiles where age_band is null)
    as perfis_sem_faixa,
  (select count(*) from pg_policies
    where schemaname = 'public' and policyname like '%\_age\_gate\_%')
    as politicas_idade,
  -- Quarentena: gatilhos/políticas quebrados devem ser 0. Funções
  -- quebradas podem sobrar (execute revogado; ex.: admin_delete_content
  -- antiga) — contagem informativa, não é falha.
  (select count(*) from pg_trigger t
     join pg_class c on c.oid = t.tgrelid
     join pg_namespace n on n.oid = c.relnamespace
     join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal and n.nspname in ('public', 'auth')
      and pg_temp.bora_legado_quebrado(p.prosrc))
    as gatilhos_legados_quebrados,
  (select count(*) from pg_policies
    where schemaname = 'public'
      and (coalesce(qual, '') || ' ' || coalesce(with_check, ''))
          ~ '\mposts\M')
    as politicas_com_posts,
  (select count(*) from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and pg_temp.bora_legado_quebrado(p.prosrc))
    as funcoes_legadas_quebradas;

drop function if exists pg_temp.bora_quarentena(boolean);
drop function if exists pg_temp.bora_legado_quebrado(text);

commit;

notify pgrst, 'reload schema';
