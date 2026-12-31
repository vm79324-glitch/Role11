-- Bora, Uruguaiana! — 07: testes de permissão (SOMENTE VERIFICAÇÃO)
-- Rodar no SQL Editor do Supabase DEPOIS do 05 corrigido e do 06.
-- Tudo dentro de UMA transação com ROLLBACK no fim: nenhum dado de
-- teste fica gravado, nenhuma conta falsa permanente é criada,
-- Vinicius não é bloqueado e nenhum dado real é apagado. Os
-- "usuários" são perfis temporários dentro da transação, removidos
-- pelo rollback.
-- Resultado esperado: linhas "PASSOU"/"FALHOU" por teste; zero FALHOU.
-- Se uma tabela/coluna ainda não existir, o teste correspondente sai
-- como "PULADO" (não é falha do banco, é etapa ainda não aplicada).
-- Não depende de birth_date: idade é só faixa (age_band), e um teste
-- confere que current_user_age() legada não lê mais birth_date.
--
-- Correção 2 (posts): teste de estrutura confere que não sobrou
-- gatilho/política legado referenciando posts/birth_date/objeto
-- inexistente (quarentena do 05/06); inserts temporários montam as
-- colunas que existirem (display_name/name/title/role opcionais) e
-- respeitam o tipo de events.id (text ou uuid). Auditoria contra as
-- 17 tabelas reais: tocadas = profiles, events, event_interests,
-- admin_users (reais); place_interests é do 06 (só to_regclass).
-- Nenhuma referência a posts/admins/birth_date como objeto esperado.
--
-- Correção em relação à versão anterior: os resultados são gravados
-- sempre como postgres (papel restaurado antes de inserir), porque
-- anon/authenticated não têm INSERT na tabela temporária de
-- resultados — antes, isso derrubava o bloco do visitante.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

create temp table resultados (teste text, resultado text) on commit drop;

-- Detector de legado quebrado (mesmo critério da quarentena do 05/06).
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

-- 0. Estrutura do 05/06 presente? ------------------------------------------
do $$
begin
  insert into resultados values ('sem coluna birth_date em profiles',
    case when exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'profiles'
                         and column_name = 'birth_date')
         then 'FALHOU: birth_date existe (decisao: so faixa etaria)'
         else 'PASSOU' end);
  insert into resultados values ('current_user_age sem birth_date',
    case when exists (select 1 from pg_proc p
                       join pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public'
                        and p.proname = 'current_user_age'
                        and p.prosrc ilike '%birth_date%')
         then 'FALHOU: rodar o 05 corrigido'
         else 'PASSOU' end);
  insert into resultados values ('colunas do 05 (age_band/account_blocked/age_rating)',
    case when exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'profiles'
                         and column_name = 'age_band')
          and exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'profiles'
                         and column_name = 'account_blocked')
          and (select count(*) from information_schema.columns
                where table_schema = 'public'
                  and column_name = 'age_rating'
                  and table_name in ('events', 'businesses', 'places')) = 3
         then 'PASSOU'
         else 'PULADO: SQL 05 ainda nao aplicado' end);
  insert into resultados values ('sem gatilho/politica legado com posts/birth_date',
    case when (select count(*) from pg_trigger t
                 join pg_class c on c.oid = t.tgrelid
                 join pg_namespace n on n.oid = c.relnamespace
                 join pg_proc p on p.oid = t.tgfoid
                where not t.tgisinternal
                  and n.nspname in ('public', 'auth')
                  and pg_temp.bora_legado_quebrado(p.prosrc)) = 0
          and (select count(*) from pg_policies
                where schemaname = 'public'
                  and (coalesce(qual, '') || ' '
                       || coalesce(with_check, '')) ~ '\mposts\M') = 0
         then 'PASSOU'
         else 'FALHOU: rodar o 05 corrigido 2 (quarentena)' end);
  insert into resultados values ('estruturas do 06 (kind/place_interests)',
    case when exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'event_interests'
                         and column_name = 'kind')
          and to_regclass('public.place_interests') is not null
         then 'PASSOU'
         else 'PULADO: SQL 06 ainda nao aplicado' end);
end $$;

