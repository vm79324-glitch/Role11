-- Bora, Uruguaiana! — 04b: auditoria SOMENTE LEITURA do banco real
-- ---------------------------------------------------------------------------
-- RODAR ESTE ARQUIVO PRIMEIRO, antes de aplicar o 04.
--
-- Correção 2026-12-31 (achado do navegador): o banco real tem 17 tabelas
-- public — admin_users, app_settings, business_members, businesses, deals,
-- event_interests, events, favorites, notifications, owner_claims, places,
-- profiles, promo_likes, promos, reports, reviews, submissions — todas com
-- RLS ligado e nenhuma com RLS forçado. NÃO existe public.admins: os
-- administradores reais ficam em public.admin_users. Versões anteriores
-- desta auditoria/04 ignoravam app_settings, business_members e
-- notifications e podiam falhar ao consultar tabela/coluna ausente.
--
-- Esta versão é robusta a tabela/coluna ausente: contagens e distribuições
-- de status usam consulta dinâmica guardada por to_regclass/information_
-- schema, e o restante lê só catálogos. Nenhuma consulta devolve linha de
-- usuário, e-mail ou UID — só contagens, nomes de objetos e metadados.
--
-- Como rodar no SQL Editor do Supabase: UMA consulta por vez (Q1, Q2, ...),
-- copiando o resultado de cada uma. Colar tudo de uma vez costuma mostrar
-- só o último resultado. Nada aqui altera dados.
-- Nenhum segredo neste arquivo.

-- Q1. Checklist das 17 tabelas reais esperadas (+ admins, que NÃO deve
--     existir) e de tabelas opcionais de esquemas anteriores. Mostra o que
--     existe, RLS ligado/forçado e estimativa de linhas do catálogo.
select esperado.tabela,
       (c.oid is not null) as existe,
       c.relrowsecurity as rls_ligado,
       c.relforcerowsecurity as rls_forcado,
       case when c.oid is null then null
            else greatest(c.reltuples, 0)::bigint end as linhas_estimadas
  from unnest(array[
         'admin_users','app_settings','business_members','businesses',
         'deals','event_interests','events','favorites','notifications',
         'owner_claims','places','profiles','promo_likes','promos',
         'reports','reviews','submissions',
         -- não deve existir (administrador é admin_users):
         'admins',
         -- opcionais de esquemas anteriores; ausência é aceitável:
         'business_hours','interests','moderation_actions','payments',
         'subscriptions'
       ]) as esperado(tabela)
  left join pg_namespace n on n.nspname = 'public'
  left join pg_class c on c.relnamespace = n.oid
                      and c.relname = esperado.tabela
                      and c.relkind in ('r', 'p')
 order by esperado.tabela;

-- Q2. Contagem EXATA de linhas das 17 tabelas reais (só das que existem;
--     tabela ausente aparece com existe=false e linhas=null, sem erro).
--     admin_users entra só como contagem — nenhum UID é devolvido.
select esperado.tabela,
       (to_regclass('public.' || esperado.tabela) is not null) as existe,
       case when to_regclass('public.' || esperado.tabela) is null then null
            else (xpath('/row/contagem/text()',
                        query_to_xml(
                          format('select count(*) as contagem from public.%I',
                                 esperado.tabela),
                          true, true, '')))[1]::text::bigint
       end as linhas
  from unnest(array[
         'admin_users','app_settings','business_members','businesses',
         'deals','event_interests','events','favorites','notifications',
         'owner_claims','places','profiles','promo_likes','promos',
         'reports','reviews','submissions'
       ]) as esperado(tabela)
 order by esperado.tabela;

-- Q3. Colunas de todas as tabelas/views public (nome, tipo, nulidade,
--     padrão). Confirma: coluna de dono/membro/destinatário de cada tabela
--     (user_id? owner_id? created_by? recipient_id? member_id?), existência
--     e tipo de status/role, e coluna sensível (email, telefone, documento,
--     nota interna) em deals/promos/reviews/app_settings/notifications.
select table_name as tabela, ordinal_position as posicao,
       column_name as coluna, data_type as tipo,
       is_nullable as aceita_nulo, column_default as padrao
  from information_schema.columns
 where table_schema = 'public'
 order by table_name, ordinal_position;

-- Q4. Colunas "relevantes" por tabela real: dono/membro/destinatário,
--     status/role e nomes sensíveis. É o resumo que decide as políticas
--     do 04 sem precisar ler a Q3 inteira.
select table_name as tabela, column_name as coluna, data_type as tipo
  from information_schema.columns
 where table_schema = 'public'
   and table_name in ('admin_users','app_settings','business_members',
                      'businesses','deals','event_interests','events',
                      'favorites','notifications','owner_claims','places',
                      'profiles','promo_likes','promos','reports','reviews',
                      'submissions')
   and (column_name in ('id','user_id','owner_id','created_by','author_id',
                        'claimant_id','submitted_by','profile_id',
                        'reporter_id','recipient_id','member_id',
                        'business_id','event_id','place_id','status','role',
                        'account_type','is_public','published','visible')
        or column_name ~* '(email|e_mail|phone|telefone|whatsapp|cpf|cnpj|document|password|senha|token|secret|internal|privad|admin_note|moderation|birth|nascimento)')
 order by table_name, ordinal_position;

-- Q5. Todas as políticas RLS atuais. Alerta: política permissiva com
--     condicao = 'true' para anon/authenticated em tabela privada
--     (profiles, reports, notifications, submissions, owner_claims,
--     favorites, event_interests, promo_likes, business_members,
--     app_settings, admin_users).
select tablename as tabela, policyname as politica, cmd as comando,
       roles as papeis, permissive as permissiva,
       qual as condicao_using, with_check as condicao_with_check
  from pg_policies
 where schemaname = 'public'
 order by tablename, policyname;

-- Q6. Grants de tabela para anon/authenticated/PUBLIC nas 17 tabelas
--     reais (e em qualquer outra tabela public). PUBLIC vale para todo
--     mundo, inclusive anon: escrita para PUBLIC é sinal de alerta.
select table_name as tabela, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.role_table_grants
 where table_schema = 'public'
   and grantee in ('anon', 'authenticated', 'PUBLIC')
 group by table_name, grantee
 order by table_name, grantee;

-- Q7. Grants por coluna. Grant de coluna sobrevive a "revoke all on
--     table", por isso o 04 revoga também por coluna antes de conceder o
--     mínimo. Atenção a select em coluna sensível para anon.
select table_name as tabela, column_name as coluna, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.column_privileges
 where table_schema = 'public'
   and grantee in ('anon', 'authenticated', 'PUBLIC')
 group by table_name, column_name, grantee
 order by table_name, column_name, grantee;

-- Q8. Views do schema public: definição, opções (security_invoker?) e
--     grants. View comum roda com direitos do dono e IGNORA o RLS das
--     tabelas de baixo: view que expõe linha de usuário vaza mesmo com a
--     tabela endurecida. Reportar a definição completa de cada view.
select c.relname as view, c.reloptions as opcoes,
       pg_get_viewdef(c.oid, true) as definicao
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind in ('v', 'm')
 order by c.relname;

select table_name as view, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.role_table_grants
 where table_schema = 'public'
   and grantee in ('anon', 'authenticated', 'PUBLIC')
   and table_name in (select c.relname from pg_class c
                        join pg_namespace n on n.oid = c.relnamespace
                       where n.nspname = 'public' and c.relkind in ('v', 'm'))
 group by table_name, grantee
 order by table_name, grantee;

-- Q9. Funções do schema public: security definer ou não, e quem pode
--     executar (anon/authenticated/PUBLIC de verdade, via
--     has_function_privilege — ACL nulo significa execute para PUBLIC).
--     Função security definer executável por anon/authenticated sem
--     checagem interna de is_admin() é caminho de escalação: reportar.
select p.proname as funcao,
       pg_get_function_identity_arguments(p.oid) as argumentos,
       p.prosecdef as security_definer,
       has_function_privilege('anon', p.oid, 'execute') as anon_executa,
       has_function_privilege('authenticated', p.oid, 'execute')
         as authenticated_executa,
       coalesce(array_to_string(p.proacl, ' | '),
                '(padrao: execute para PUBLIC)') as acl
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
 order by p.proname, argumentos;

-- Q10. Gatilhos (triggers) das tabelas public, sem os internos de FK.
select event_object_table as tabela, trigger_name as gatilho,
       action_timing as momento, event_manipulation as evento,
       action_statement as acao
  from information_schema.triggers
 where trigger_schema = 'public'
 order by tabela, gatilho, evento;

-- Q11. Valores reais de status/role nas tabelas que tiverem essa coluna
--      (só contagens por valor; nenhum dado pessoal). Consulta dinâmica
--      guardada: tabela sem a coluna simplesmente não aparece, sem erro.
--      Confirma o vocabulário de "público" (published/approved/active/
--      visible/public) e de papel (admin/owner/member/user...) antes de
--      o 04 endurecer.
select esperado.tabela, esperado.coluna,
       (xpath('/row/valor/text()', linha))[1]::text as valor,
       (xpath('/row/linhas/text()', linha))[1]::text::bigint as linhas
  from (select t.tabela, c.coluna
          from unnest(array[
                 'app_settings','business_members','businesses','deals',
                 'events','notifications','owner_claims','places',
                 'profiles','promos','reports','reviews','submissions'
               ]) as t(tabela)
          cross join unnest(array['status', 'role']) as c(coluna)
         where to_regclass('public.' || t.tabela) is not null
           and exists (select 1 from information_schema.columns col
                        where col.table_schema = 'public'
                          and col.table_name = t.tabela
                          and col.column_name = c.coluna)) as esperado
  cross join lateral unnest(xpath('/table/row',
    query_to_xml(format(
      'select %I::text as valor, count(*) as linhas from public.%I '
      || 'group by %I order by %I',
      esperado.coluna, esperado.tabela, esperado.coluna, esperado.coluna),
      true, true, ''))) as linha
 order by esperado.tabela, esperado.coluna, valor;

-- Q12. Chaves estrangeiras do schema public (para onde cada tabela
--      aponta: ex. business_members.business_id -> businesses,
--      notifications.user_id -> profiles/auth). Só metadados.
select tc.table_name as tabela, kcu.column_name as coluna,
       ccu.table_schema as schema_destino, ccu.table_name as tabela_destino,
       ccu.column_name as coluna_destino, rc.delete_rule as ao_apagar
  from information_schema.table_constraints tc
  join information_schema.key_column_usage kcu
    on kcu.constraint_schema = tc.constraint_schema
   and kcu.constraint_name = tc.constraint_name
  join information_schema.referential_constraints rc
    on rc.constraint_schema = tc.constraint_schema
   and rc.constraint_name = tc.constraint_name
  join information_schema.constraint_column_usage ccu
    on ccu.constraint_schema = rc.unique_constraint_schema
   and ccu.constraint_name = rc.unique_constraint_name
 where tc.constraint_schema = 'public'
   and tc.constraint_type = 'FOREIGN KEY'
 order by tabela, coluna;

-- Q13. Sequências e privilégios padrão. Sequência: insert pelo cliente em
--      tabela com id serial precisa de USAGE (o 04 não concede às cegas).
--      Default privileges: se anon/authenticated ganham tudo por padrão,
--      cada tabela nova nasce exposta até alguém revogar.
select sequence_name as sequencia, data_type as tipo
  from information_schema.sequences
 where sequence_schema = 'public'
 order by sequence_name;

select pg_get_userbyid(d.defaclrole) as papel_criador,
       n.nspname as schema,
       case d.defaclobjtype when 'r' then 'tabela' when 'S' then 'sequencia'
                            when 'f' then 'funcao' when 'T' then 'tipo'
                            else d.defaclobjtype::text end as tipo_objeto,
       array_to_string(d.defaclacl, ' | ') as acl_padrao
  from pg_default_acl d
  left join pg_namespace n on n.oid = d.defaclnamespace
 order by papel_criador, schema, tipo_objeto;

-- Q14. Conferência rápida do núcleo e das tabelas privadas: anon não pode
--      ter grant em profiles/reports/notifications/submissions/
--      owner_claims/favorites/event_interests/promo_likes/
--      business_members/app_settings/admin_users; em businesses/events/
--      places, anon só pode ter SELECT (o RLS limita às linhas
--      aprovadas/publicadas).
select table_name as tabela, grantee as papel,
       string_agg(privilege_type, ', ' order by privilege_type) as privilegios
  from information_schema.role_table_grants
 where table_schema = 'public'
   and table_name in ('profiles','reports','businesses','events','places',
                      'notifications','submissions','owner_claims',
                      'favorites','event_interests','promo_likes',
                      'business_members','app_settings','admin_users')
   and grantee in ('anon', 'authenticated', 'PUBLIC')
 group by table_name, grantee
 order by table_name, grantee;

-- Fim da auditoria. Ordem segura completa:
--   1) rodar Q1–Q14 e reportar os resultados;
--   2) confirmar/ajustar no 04: vocabulário de status público e de role,
--      nomes das colunas de dono/membro/destinatário e colunas sensíveis;
--   3) só então aplicar o 04 inteiro, de uma vez, no SQL Editor;
--   4) conferir a linha de verificação que o 04 retorna no fim e testar o
--      app logado como administrador (listas) e deslogado (só publicado).
