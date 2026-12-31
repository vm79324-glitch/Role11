-- Bora, Uruguaiana! — 04b: auditoria SOMENTE LEITURA do banco real
-- ---------------------------------------------------------------------------
-- RODAR ESTE ARQUIVO PRIMEIRO, antes de aplicar o 04.
--
-- Por quê: as tabelas antigas (deals, promos, reviews, submissions,
-- owner_claims, favorites, event_interests, promo_likes) e as views antigas
-- (event_interest_counts, place_rating_summary, promo_like_counts) nunca
-- tiveram colunas/políticas/grants auditados. O 04 foi escrito de forma
-- defensiva (nega por padrão quando algo é desconhecido), mas aplicar sem
-- olhar pode esconder conteúdo público legítimo (ex.: se o status de deals
-- usar valores diferentes de published/approved/active) ou deixar de fora
-- uma coluna de dono com nome inesperado. Esta auditoria mostra o estado
-- real para confirmar/ajustar o 04 antes de endurecer.
--
-- Como rodar no SQL Editor do Supabase:
--   * Rode UMA consulta por vez (Q1, Q2, ...) e copie o resultado de cada
--     uma para reportar. Colar tudo de uma vez costuma mostrar só o último
--     resultado.
--   * Nada aqui altera dados: são só SELECTs em catálogos do Postgres.
--     Nenhuma consulta lê linhas de usuários (sem e-mails, sem UIDs); a Q9
--     só conta linhas por valor de status.
--   * Se uma consulta der erro porque a tabela/coluna não existe, anote o
--     erro e siga para a próxima: isso também é informação da auditoria.
-- Nenhum segredo neste arquivo.

-- Q1. Tabelas e views do schema public, com RLS ligado ou não.
--     (linhas_estimadas é estimativa do catálogo, não contagem exata.)
select c.relname as objeto,
       case c.relkind when 'r' then 'tabela' when 'p' then 'tabela_particionada'
                      when 'v' then 'view' when 'm' then 'view_materializada'
                      else c.relkind::text end as tipo,
       c.relrowsecurity as rls_ligado,
       c.relforcerowsecurity as rls_forcado,
       greatest(c.reltuples, 0)::bigint as linhas_estimadas
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm')
 order by c.relkind, c.relname;

-- Q2. Colunas de todas as tabelas/views public (nome, tipo, nulidade,
--     padrão). É daqui que se confirma: coluna de dono de cada tabela
--     antiga (user_id? owner_id? created_by? outro nome?), existência e
--     tipo da coluna status, e se há coluna sensível (email, telefone,
--     documento, nota interna) em deals/promos/reviews.
select table_name as tabela, ordinal_position as posicao,
       column_name as coluna, data_type as tipo,
       is_nullable as aceita_nulo, column_default as padrao
  from information_schema.columns
 where table_schema = 'public'
 order by table_name, ordinal_position;

-- Q3. Todas as políticas RLS atuais. Atenção especial a política
--     permissiva com condicao = 'true' para anon/authenticated em tabela
--     privada (profiles, reports, submissions, owner_claims, favorites,
--     event_interests, promo_likes, payments, admin_users).
select tablename as tabela, policyname as politica, cmd as comando,
       roles as papeis, permissive as permissiva,
       qual as condicao_using, with_check as condicao_with_check
  from pg_policies
 where schemaname = 'public'
 order by tablename, policyname;

-- Q4. Grants de tabela para anon/authenticated/PUBLIC.
--     PUBLIC vale para todo mundo, inclusive anon: grant de escrita para
--     PUBLIC em qualquer tabela é sinal de alerta.
select table_name as tabela, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.role_table_grants
 where table_schema = 'public'
   and grantee in ('anon', 'authenticated', 'PUBLIC')
 group by table_name, grantee
 order by table_name, grantee;

-- Q5. Grants por coluna (ex.: insert/update só em algumas colunas de
--     profiles). Grant de coluna sobrevive a "revoke all on table", por
--     isso o 04 revoga também por coluna antes de conceder o mínimo.
select table_name as tabela, column_name as coluna, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.column_privileges
 where table_schema = 'public'
   and grantee in ('anon', 'authenticated', 'PUBLIC')
 group by table_name, column_name, grantee
 order by table_name, column_name, grantee;

-- Q6. Definição das views antigas e se usam security_invoker.
--     View comum roda com os direitos do dono e IGNORA o RLS das tabelas
--     de baixo para quem consulta: se uma view de "contagem" na verdade
--     expõe linhas de usuários, ela vaza mesmo com a tabela endurecida.
--     Reportar a definição completa das três.
select c.relname as view, c.reloptions as opcoes,
       pg_get_viewdef(c.oid, true) as definicao
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind in ('v', 'm')
 order by c.relname;

-- Q7. Funções do schema public: quem pode executar e se são
--     security definer (rodam com direitos do dono). Sem o corpo das
--     funções nesta consulta; se alguma função antiga desconhecida tiver
--     execute para anon/authenticated, reportar o nome para auditar o
--     corpo antes de qualquer decisão.
select p.proname as funcao,
       pg_get_function_identity_arguments(p.oid) as argumentos,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proacl, ' | '), '(padrao: execute para PUBLIC)') as acl
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
 order by p.proname, argumentos;

-- Q8. Gatilhos (triggers) das tabelas public, sem os internos de FK.
select event_object_table as tabela, trigger_name as gatilho,
       action_timing as momento, event_manipulation as evento,
       action_statement as acao
  from information_schema.triggers
 where trigger_schema = 'public'
 order by tabela, gatilho, evento;

-- Q9. Valores reais de status nas tabelas antigas que tiverem essa coluna
--     (só contagens, nenhum dado pessoal). Rodar apenas as linhas das
--     tabelas em que a Q2 mostrou coluna status; erro nas outras é
--     esperado e deve ser anotado. É isto que confirma se
--     published/approved/active/visible/public é o vocabulário certo de
--     "conteúdo público" ou se o 04 precisa de ajuste antes de aplicar.
--     São consultas separadas de propósito: rodar uma por vez, só nas
--     tabelas em que a Q2 mostrou coluna status.
select status::text as status_deals, count(*) as linhas
  from public.deals group by status order by status;
select status::text as status_promos, count(*) as linhas
  from public.promos group by status order by status;
select status::text as status_reviews, count(*) as linhas
  from public.reviews group by status order by status;
select status::text as status_submissions, count(*) as linhas
  from public.submissions group by status order by status;
select status::text as status_owner_claims, count(*) as linhas
  from public.owner_claims group by status order by status;

-- Q10. Sequências do schema public (se alguma tabela antiga usa id serial,
--      insert pelo cliente precisa de USAGE na sequência; o 04 não concede
--      isso às cegas — reportar para decidir).
select sequence_name as sequencia, data_type as tipo
  from information_schema.sequences
 where sequence_schema = 'public'
 order by sequence_name;

-- Q11. Privilégios padrão (default privileges): o que tabelas/funções novas
--      criadas no futuro recebem automaticamente. Se anon/authenticated
--      ganham tudo por padrão, cada tabela nova nasce exposta até alguém
--      revogar — o 04 traz a correção como seção opcional comentada.
select pg_get_userbyid(d.defaclrole) as papel_criador,
       n.nspname as schema,
       case d.defaclobjtype when 'r' then 'tabela' when 'S' then 'sequencia'
                            when 'f' then 'funcao' when 'T' then 'tipo'
                            else d.defaclobjtype::text end as tipo_objeto,
       array_to_string(d.defaclacl, ' | ') as acl_padrao
  from pg_default_acl d
  left join pg_namespace n on n.oid = d.defaclnamespace
 order by papel_criador, schema, tipo_objeto;

-- Q12. Conferência rápida do núcleo já reconciliado (profiles, reports,
--      businesses, events): anon não pode ter grant em profiles/reports;
--      em businesses/events, anon só pode ter SELECT (o RLS é que limita
--      às linhas aprovadas/publicadas).
select table_name as tabela, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.role_table_grants
 where table_schema = 'public'
   and table_name in ('profiles', 'reports', 'businesses', 'events')
   and grantee in ('anon', 'authenticated', 'PUBLIC')
 group by table_name, grantee
 order by table_name, grantee;

-- Fim da auditoria. Ordem segura completa:
--   1) rodar Q1–Q12 e reportar os resultados;
--   2) confirmar/ajustar no 04: vocabulário de status público, nomes das
--      colunas de dono e colunas sensíveis das tabelas antigas;
--   3) só então aplicar o 04 inteiro, de uma vez, no SQL Editor;
--   4) conferir a linha de verificação que o 04 retorna no fim e testar o
--      app logado como administrador (listas) e deslogado (só publicado).
