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
