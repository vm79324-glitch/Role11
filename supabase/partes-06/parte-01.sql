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

