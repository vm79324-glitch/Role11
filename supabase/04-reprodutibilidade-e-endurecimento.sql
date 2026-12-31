-- Bora, Uruguaiana! — 04: reprodutibilidade + endurecimento
-- ---------------------------------------------------------------------------
-- Aplicar no SQL Editor do Supabase, projeto "Bora Uruguaiana", DEPOIS de
-- rodar 04b-auditoria.sql e reportar os resultados (ver ordem no fim do
-- 04b). Pressupõe a migração 03 já aplicada e o administrador único já
-- vinculado. NÃO é esquema para projeto novo (para isso existe o
-- 01-schema.sql) e NÃO deve ser aplicado por cima de um banco sem o 03.
--
-- O que este arquivo faz, numa transação só (se algo falhar, nada muda) e
-- de forma idempotente (rodar de novo não duplica nem apaga):
--   1. Incorpora as correções que foram feitas direto no banco depois do
--      03 (businesses.neighborhood, events.period, events.location_text,
--      grants de leitura das listas do administrador e reload do
--      PostgREST), de forma segura e repetível: coluna que já existe não
--      é recriada, nulo vira o padrão do esquema, period inválido vira
--      'dia' (mesma normalização do 03).
--   2. Reafirma RLS + grants + políticas do núcleo reconciliado
--      (profiles, reports, businesses, events e as demais tabelas do 03),
--      removendo qualquer política/grant extra que tenha entrado direto
--      no banco. Privacidade não afrouxa: profiles e reports continuam
--      sem nenhum acesso anon; businesses pendentes e events não
--      publicados continuam invisíveis para anon (grant de SELECT com
--      RLS filtrando as linhas aprovadas/publicadas).
--   3. Endurece as tabelas antigas que o 03 preservou sem auditar
--      (deals, promos, reviews, submissions, owner_claims, favorites,
--      event_interests, promo_likes) com blocos defensivos que só agem
--      sobre tabela/coluna que realmente existe. Sem inventar coluna:
--      dono é detectado entre nomes prováveis, leitura pública só existe
--      se houver coluna status com valor de publicado/aprovado, e o que
--      for desconhecido cai em negar (só administrador), nunca em abrir.
--   4. Tira escrita das views antigas de contagem/resumo e reafirma que
--      funções administrativas antigas não são executáveis pelo cliente.
-- Nenhum dado é apagado. Nenhum segredo neste arquivo.
--
-- Sobre profiles e o grant de SELECT (decisão registrada):
--   Hoje authenticated tem SELECT de tabela em profiles, mas a política
--   RLS só deixa ver a própria linha (administrador vê todas). Ou seja:
--   ninguém lê o e-mail de outra pessoa; cada um lê o próprio e o
--   administrador lê todos, embora a lista do app nem peça e-mail
--   (select=id,display_name,account_type,status,created_at).
--   A defesa em profundidade seria grant por coluna, sem email/role/
--   blocked_* — a seção 6 traz esse SQL pronto, mas COMENTADO, porque
--   ligá-lo hoje quebraria o insert de perfil do app: o app faz
--   POST /rest/v1/profiles com "return=representation" e sem ?select=,
--   e o PostgREST devolve a linha inteira (RETURNING *), o que exige
--   SELECT em todas as colunas. Com grant por coluna esse insert passaria
--   a falhar justamente no caminho de recuperação de perfil. Para ligar:
--   primeiro mudar o app para POST /rest/v1/profiles?select=id,
--   account_type,display_name,status (e qualquer update futuro com
--   return=representation também precisa de ?select= explícito), publicar,
--   e só então descomentar a seção 6. Troca envolvida: o administrador
--   também perde email/role/motivo de bloqueio pela Data API; se a tela
--   de ADM um dia precisar disso, o caminho é uma função security definer
--   que confira is_admin() e devolva só para ele, não reabrir o grant.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- ---------------------------------------------------------------------------
-- 0. Pré-condições: sem o 03 aplicado, abortar sem tocar em nada
-- ---------------------------------------------------------------------------

do $$
declare
  v_faltando text;
begin
  select string_agg(t, ', ' order by t) into v_faltando
    from unnest(array['profiles','admin_users','businesses','business_hours',
                      'places','events','interests','reports',
                      'moderation_actions','payments','subscriptions']) as t
   where to_regclass('public.' || t) is null;
  if v_faltando is not null then
    raise exception '04 abortado: tabelas do 03 ausentes (%). Aplicar o 03 antes.', v_faltando;
  end if;

  select string_agg(sig, ', ' order by sig) into v_faltando
    from unnest(array['public.is_admin()', 'public.am_i_admin()',
                      'public.is_active_user()', 'public.profile_is_active(uuid)',
                      'public.admin_block_user(uuid, text)',
                      'public.admin_unblock_user(uuid)',
                      'public.admin_review_business(uuid, text)',
                      'public.admin_remove_event(uuid, text)',
                      'public.admin_review_report(uuid, text)']) as sig
   where to_regprocedure(sig) is null;
  if v_faltando is not null then
    raise exception '04 abortado: funções do 03 ausentes (%). Aplicar o 03 antes.', v_faltando;
  end if;

  -- Colunas que este arquivo NÃO inventa (identidade/dono/título do
  -- esquema antigo e das consultas do app). Se faltar alguma, é sinal de
  -- banco diferente do esperado: abortar e auditar com o 04b.
  select string_agg(tabela || '.' || coluna, ', ' order by tabela, coluna)
    into v_faltando
    from (values ('profiles','id'), ('profiles','email'), ('profiles','name'),
                 ('profiles','avatar_url'), ('profiles','role'),
                 ('businesses','id'), ('businesses','owner_id'),
                 ('businesses','name'),
                 ('events','id'), ('events','title'),
                 ('reports','id'), ('reports','reporter_id'),
                 ('reports','target_type'), ('reports','target_id'),
                 ('reports','reason')) as v(tabela, coluna)
   where not exists (select 1 from information_schema.columns c
                      where c.table_schema = 'public'
                        and c.table_name = v.tabela
                        and c.column_name = v.coluna);
  if v_faltando is not null then
    raise exception '04 abortado: colunas esperadas ausentes (%). Rodar o 04b e reportar.', v_faltando;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 1. Colunas das correções diretas + alinhamento com o 03 (aditivo)
-- ---------------------------------------------------------------------------

-- businesses pode ter nascido no esquema antigo (o "create table if not
-- exists" do 03 não adiciona coluna em tabela que já existe) — foi assim
-- que neighborhood faltou. Adicionar o que o 03 pretendia, sem tocar em
-- id/owner_id/name, que a pré-condição já confirmou.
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

-- events idem: period/location_text foram adicionados direto no banco;
-- aqui entram com padrão e, abaixo, normalização + trava de valores.
alter table public.events
  add column if not exists organizer_id uuid references public.profiles (id) on delete cascade,
  add column if not exists business_id uuid references public.businesses (id) on delete set null,
  add column if not exists created_by uuid,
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

alter table public.profiles
  add column if not exists account_type text not null default 'pf',
  add column if not exists display_name text not null default '',
  add column if not exists status text not null default 'active',
  add column if not exists blocked_reason text,
  add column if not exists blocked_at timestamptz,
  add column if not exists blocked_by uuid references auth.users (id),
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

alter table public.reports
  add column if not exists details text not null default '',
  add column if not exists status text not null default 'open',
  add column if not exists reviewed_by uuid references auth.users (id),
  add column if not exists reviewed_at timestamptz,
  add column if not exists created_at timestamptz not null default now();

-- Normalização mínima (mesma do 03): só corrige nulo/fora do vocabulário
-- nas colunas cuja trava é conhecida. Status de businesses NÃO é
-- normalizado além de nulo: vocabulário antigo desconhecido não vira
-- 'pending' à força (a política já só expõe 'approved' ao público).
update public.businesses set neighborhood = '' where neighborhood is null;
update public.businesses set status = 'pending' where status is null;
update public.events set location_text = '' where location_text is null;
update public.events set period = 'dia'
 where period is null or period::text not in ('dia', 'noite', 'madrugada');
update public.events set category = 'cultura'
 where category is null
    or category::text not in ('esporte','jovens','rimas','cursos','cultura','natureza','noite');
update public.events set status = 'draft'
 where status is null
    or status::text not in ('draft','pending_payment','published','cancelled','removed');
update public.profiles set display_name = '' where display_name is null;
update public.profiles set account_type = 'pf'
 where account_type is null or account_type::text not in ('pf', 'empresa');
update public.profiles set status = 'active'
 where status is null or status::text not in ('active', 'blocked');
update public.profiles set role = 'user'
 where role is null or role::text not in ('user', 'admin');
update public.reports set details = '' where details is null;
update public.reports set status = 'open' where status is null;
update public.businesses set description = '' where description is null;
update public.businesses set category = 'comercio' where category is null;
update public.businesses set address_text = '' where address_text is null;
update public.events set description = '' where description is null;
update public.events set price_cents = 500 where price_cents is null;

alter table public.businesses
  alter column neighborhood set default '',
  alter column neighborhood set not null,
  alter column description set default '',
  alter column description set not null,
  alter column category set default 'comercio',
  alter column category set not null,
  alter column address_text set default '',
  alter column address_text set not null,
  alter column status set default 'pending',
  alter column status set not null;
alter table public.events
  alter column period set default 'dia',
  alter column period set not null,
  alter column location_text set default '',
  alter column location_text set not null,
  alter column description set default '',
  alter column description set not null,
  alter column category set default 'cultura',
  alter column category set not null,
  alter column status set default 'draft',
  alter column status set not null,
  alter column price_cents set default 500,
  alter column price_cents set not null;
alter table public.profiles
  alter column account_type set default 'pf',
  alter column account_type set not null,
  alter column display_name set default '',
  alter column display_name set not null,
  alter column status set default 'active',
  alter column status set not null,
  alter column role set default 'user';
alter table public.reports
  alter column details set default '',
  alter column details set not null,
  alter column status set default 'open',
  alter column status set not null;

-- Travas de vocabulário que faltarem (sem duplicar as do 03). A de
-- neighborhood só entra se os dados atuais já couberem: dado existente
-- maior que 80 caracteres não é truncado nem apaga a transação inteira;
-- fica registrado em NOTICE para tratar depois.
do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'events_period_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_period_check
      check (period in ('dia', 'noite', 'madrugada'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'events_category_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_category_check
      check (category in ('esporte','jovens','rimas','cursos','cultura','natureza','noite'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'events_status_check'
                    and conrelid = 'public.events'::regclass) then
    alter table public.events add constraint events_status_check
      check (status in ('draft','pending_payment','published','cancelled','removed'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_account_type_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_account_type_check
      check (account_type in ('pf', 'empresa'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_status_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_status_check
      check (status in ('active', 'blocked'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'profiles_role_check'
                    and conrelid = 'public.profiles'::regclass) then
    alter table public.profiles add constraint profiles_role_check
      check (role in ('user', 'admin'));
  end if;
  if not exists (select 1 from pg_constraint
                  where conname = 'businesses_neighborhood_check'
                    and conrelid = 'public.businesses'::regclass) then
    if exists (select 1 from public.businesses
                where char_length(neighborhood) > 80) then
      raise notice 'businesses.neighborhood tem valor com mais de 80 caracteres: trava de tamanho nao aplicada, revisar dado existente.';
    else
      alter table public.businesses add constraint businesses_neighborhood_check
        check (char_length(neighborhood) <= 80);
    end if;
  end if;
end $$;

create index if not exists idx_events_public
  on public.events (status, starts_at);
create index if not exists idx_businesses_public
  on public.businesses (status);
create index if not exists idx_reports_open
  on public.reports (status, created_at);

-- ---------------------------------------------------------------------------
-- 2. Núcleo reconciliado: RLS ligado, grants mínimos, políticas do 03
--    (remove política/grant extra vindo de correção direta no banco)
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

do $$
declare
  v_pol record;
  v_col record;
begin
  -- Políticas: derruba todas as do núcleo e recria só as pretendidas.
  -- Política permissiva extra é o jeito clássico de um grant "inofensivo"
  -- virar vazamento, porque políticas permissivas se somam (OR).
  for v_pol in
    select schemaname, tablename, policyname
      from pg_policies
     where schemaname = 'public'
       and tablename in ('profiles','admin_users','businesses',
                         'business_hours','places','events','interests',
                         'reports','moderation_actions','payments',
                         'subscriptions')
  loop
    execute format('drop policy %I on %I.%I',
                   v_pol.policyname, v_pol.schemaname, v_pol.tablename);
  end loop;

  -- Grants por coluna sobrevivem a "revoke all on table": revogar os dois
  -- níveis antes de conceder o mínimo de novo, senão um grant de coluna
  -- antigo (ex.: select(email) para anon) continuaria valendo.
  for v_col in
    select table_name, column_name
      from information_schema.columns
     where table_schema = 'public'
       and table_name in ('profiles','admin_users','businesses',
                          'business_hours','places','events','interests',
                          'reports','moderation_actions','payments',
                          'subscriptions')
  loop
    execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                   v_col.column_name, v_col.table_name);
  end loop;
end $$;

revoke all on table public.profiles, public.admin_users, public.businesses,
  public.business_hours, public.places, public.events, public.interests,
  public.reports, public.moderation_actions, public.payments,
  public.subscriptions from public, anon, authenticated;

-- profiles: anon nada. authenticated lê o próprio (administrador, todos)
-- — é o que as listas do ADM e o retorno do insert do app usam. Insert só
-- das colunas do app; update só nome/foto. Ver decisão sobre grant por
-- coluna no cabeçalho e na seção 6.
grant select on public.profiles to authenticated;
grant insert (id, account_type, display_name) on public.profiles to authenticated;
grant update (display_name, name, avatar_url) on public.profiles to authenticated;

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

-- businesses: público só aprovada (pendente nunca para anon); dono vê as
-- próprias; administrador vê todas, inclusive a fila de pendentes.
grant select on public.businesses, public.business_hours to anon, authenticated;
grant insert, update, delete on public.businesses, public.business_hours to authenticated;

create policy businesses_read on public.businesses
  for select to anon, authenticated
  using (status = 'approved' or owner_id = auth.uid() or public.is_admin());

create policy businesses_insert on public.businesses
  for insert to authenticated
  with check (
    owner_id = auth.uid()
    and public.is_active_user()
    and status = 'pending'
    and exists (select 1 from public.profiles p
                where p.id = auth.uid() and p.account_type = 'empresa')
  );

create policy businesses_update on public.businesses
  for update to authenticated
  using ((owner_id = auth.uid() and public.is_active_user()) or public.is_admin())
  with check ((owner_id = auth.uid() and public.is_active_user()) or public.is_admin());

create policy businesses_delete on public.businesses
  for delete to authenticated
  using (owner_id = auth.uid() or public.is_admin());

create policy business_hours_read on public.business_hours
  for select to anon, authenticated
  using (exists (select 1 from public.businesses b
                 where b.id = business_id
                   and (b.status = 'approved' or b.owner_id = auth.uid()
                        or public.is_admin())));

create policy business_hours_write on public.business_hours
  for all to authenticated
  using (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid() and public.is_active_user()))
  with check (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid() and public.is_active_user()));

-- places: curadoria do administrador; público só publicado.
grant select on public.places to anon, authenticated;
grant insert, update, delete on public.places to authenticated;

create policy places_read on public.places
  for select to anon, authenticated
  using (status = 'published' or public.is_admin());

create policy places_write_admin on public.places
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- events: anon/authenticated leem só publicado de organizador ativo (ou
-- sem organizador, curadoria); dono vê os próprios em qualquer status;
-- administrador vê todos. É isto que torna seguro o grant de SELECT para
-- anon que foi dado direto no banco.
grant select on public.events to anon, authenticated;
grant insert, update, delete on public.events to authenticated;

create policy events_read on public.events
  for select to anon, authenticated
  using (
    (status = 'published' and (
       organizer_id is null
       or public.profile_is_active(organizer_id)))
    or organizer_id = auth.uid()
    or public.is_admin()
  );

create policy events_insert on public.events
  for insert to authenticated
  with check (
    organizer_id = auth.uid()
    and public.is_active_user()
    and status in ('draft', 'pending_payment')
  );

create policy events_update on public.events
  for update to authenticated
  using ((organizer_id = auth.uid() and public.is_active_user()) or public.is_admin())
  with check ((organizer_id = auth.uid() and public.is_active_user()) or public.is_admin());

create policy events_delete on public.events
  for delete to authenticated
  using (organizer_id = auth.uid() or public.is_admin());

-- interests: cada um só as próprias marcações.
grant select, insert, update, delete on public.interests to authenticated;

create policy interests_read_own on public.interests
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create policy interests_insert on public.interests
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user());

create policy interests_update on public.interests
  for update to authenticated
  using (user_id = auth.uid() and public.is_active_user())
  with check (user_id = auth.uid() and public.is_active_user());

create policy interests_delete on public.interests
  for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- reports: anon nada. Usuário ativo denuncia e vê as próprias;
-- administrador lê todas (lista do ADM) e resolve pelas funções admin_*.
grant select, insert on public.reports to authenticated;

create policy reports_insert on public.reports
  for insert to authenticated
  with check (reporter_id = auth.uid() and public.is_active_user() and status = 'open');

create policy reports_read on public.reports
  for select to authenticated
  using (reporter_id = auth.uid() or public.is_admin());

-- auditoria: só administrador lê; escrita só pelas funções admin_*.
grant select on public.moderation_actions to authenticated;

create policy moderation_read_admin on public.moderation_actions
  for select to authenticated
  using (public.is_admin());

-- pagamentos/assinaturas: dono lê os próprios; administrador lê tudo;
-- escrita só servidor (service role, que nunca vai ao cliente).
grant select on public.payments, public.subscriptions to authenticated;

create policy payments_read on public.payments
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

create policy subscriptions_read on public.subscriptions
  for select to authenticated
  using (public.is_admin() or exists (
    select 1 from public.businesses b
    where b.id = business_id and b.owner_id = auth.uid()));

-- admin_users: nenhuma política e nenhum grant = cliente sem acesso.

-- ---------------------------------------------------------------------------
-- 3. Tabelas antigas: endurecimento defensivo, sem inventar coluna
-- ---------------------------------------------------------------------------
-- Regras por tipo de tabela (o app atual não lê nenhuma delas — conteúdo
-- é demonstração local e o ADM usa o núcleo acima — então negar por
-- padrão aqui não quebra o app; no máximo esconde conteúdo antigo até a
-- auditoria confirmar o vocabulário):
--   * deals/promos: leitura pública só de linha com status publicado/
--     aprovado (se a coluna status existir); escrita só dono ativo ou
--     administrador, e dono não se publica/aprova sozinho.
--   * reviews: idem para leitura pública; sem status, vira privada do
--     autor/administrador. Autor não aprova a própria avaliação; editar
--     avaliação já aprovada exige voltar o status para não-aprovado
--     (re-moderação), porque a política barra gravar status aprovado.
--   * submissions/owner_claims: privadas do dono/administrador, sem
--     anon. Dono não se aprova. Apagar owner_claims é só administrador
--     (é pedido formal; retirada passa pela moderação), submissions o
--     dono pode apagar.
--   * favorites/event_interests/promo_likes: privadas do dono/
--     administrador, sem anon. Contagens públicas continuam pelas views
--     antigas (seção 4), que rodam com direitos do dono da view.
-- Dono é a primeira coluna existente entre user_id, owner_id, created_by,
-- author_id, claimant_id, submitted_by, profile_id, reporter_id,
-- comparada como texto (serve para uuid ou text). Se nenhuma existir,
-- ninguém além do administrador acessa a tabela pelo cliente e um NOTICE
-- registra isso. Em deals/promos/reviews, o SELECT concedido exclui
-- colunas com nome sensível (email, telefone, documento, nota interna
-- etc.) e, para anon, também a coluna do dono; consequência: select=* (e
-- return=representation sem ?select=) nessas tabelas passa a falhar para
-- o cliente, consulta com colunas explícitas continua funcionando.

do $$
declare
  rec record;
  v_pol record;
  v_col record;
  v_relkind "char";
  v_owner_col text;
  v_has_status boolean;
  v_owner_cond text;
  v_public_cond text;
  v_status_guard text;
  v_read_roles text;
  v_safe_cols text;
  v_safe_cols_anon text;
  v_sensitive constant text :=
    '(email|e_mail|phone|telefone|whatsapp|cpf|cnpj|document|password|senha|token|secret|internal|privad|admin_note|moderation|birth|nascimento|(^|_)ip(_|$))';
begin
  for rec in
    select * from (values
      ('deals', 'publico'), ('promos', 'publico'), ('reviews', 'avaliacao'),
      ('submissions', 'privado_moderado'), ('owner_claims', 'claim'),
      ('favorites', 'privado'), ('event_interests', 'privado'),
      ('promo_likes', 'privado')
    ) as v(tbl, kind)
  loop
    select c.relkind into v_relkind
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = rec.tbl;
    if v_relkind is null then
      raise notice 'tabela antiga % nao existe: nada a endurecer.', rec.tbl;
      continue;
    end if;
    if v_relkind not in ('r', 'p') then
      raise notice 'objeto antigo % nao e tabela (relkind %): pulado, auditar no 04b.', rec.tbl, v_relkind;
      continue;
    end if;

    select c.column_name into v_owner_col
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = rec.tbl
       and c.column_name in ('user_id','owner_id','created_by','author_id',
                             'claimant_id','submitted_by','profile_id','reporter_id')
     order by case c.column_name
                when 'user_id' then 1 when 'owner_id' then 2
                when 'created_by' then 3 when 'author_id' then 4
                when 'claimant_id' then 5 when 'submitted_by' then 6
                when 'profile_id' then 7 else 8 end
     limit 1;

    v_has_status := exists (select 1 from information_schema.columns c
                             where c.table_schema = 'public'
                               and c.table_name = rec.tbl
                               and c.column_name = 'status');

    v_owner_cond := case when v_owner_col is not null
                         then format('%I::text = auth.uid()::text', v_owner_col)
                         else 'false' end;

    if rec.kind in ('publico', 'avaliacao') and v_has_status then
      v_public_cond := 'status::text in (''published'',''approved'',''active'',''visible'',''public'')';
      v_read_roles := 'anon, authenticated';
    else
      v_public_cond := 'false';
      v_read_roles := 'authenticated';
    end if;

    -- Quem não é administrador não grava status de aprovado/publicado.
    -- Não vale para favorites/event_interests/promo_likes, onde um status
    -- 'active' pode ser só o estado normal da marcação.
    if v_has_status and rec.kind in ('publico','avaliacao','privado_moderado','claim') then
      v_status_guard := 'status is null or status::text not in '
        || '(''published'',''approved'',''accepted'',''active'',''visible'',''public'')';
    else
      v_status_guard := 'true';
    end if;

    execute format('alter table public.%I enable row level security', rec.tbl);

    for v_pol in
      select policyname from pg_policies
       where schemaname = 'public' and tablename = rec.tbl
    loop
      execute format('drop policy %I on public.%I', v_pol.policyname, rec.tbl);
    end loop;

    for v_col in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = rec.tbl
    loop
      execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                     v_col.column_name, rec.tbl);
    end loop;
    execute format('revoke all on table public.%I from public, anon, authenticated', rec.tbl);

    if rec.kind in ('publico', 'avaliacao') then
      -- SELECT só nas colunas não sensíveis (anon também sem a do dono).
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

    raise notice 'tabela antiga % endurecida: dono=%, status=%, leitura_publica=%',
      rec.tbl, coalesce(v_owner_col, '(nenhuma coluna de dono conhecida)'),
      v_has_status, (v_public_cond <> 'false');
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Views antigas de contagem/resumo e funções: cliente não escreve,
--    função administrativa antiga continua fora do alcance do cliente
-- ---------------------------------------------------------------------------
-- As views mantêm SELECT para anon/authenticated porque contagem pública
-- ("quantos vão", média de avaliação) é o uso provável delas e view comum
-- ignora o RLS das tabelas de baixo. Isso só é seguro se a definição for
-- mesmo agregada — conferir a Q6 do 04b antes de aplicar. Se alguma view
-- expuser linha de usuário, revogar o SELECT dela à mão e corrigir a
-- definição; este arquivo não reescreve view de definição desconhecida.

do $$
declare
  v_view text;
  v_col record;
begin
  foreach v_view in array array['event_interest_counts',
                                'place_rating_summary',
                                'promo_like_counts'] loop
    if exists (select 1 from pg_class c
                 join pg_namespace n on n.oid = c.relnamespace
                where n.nspname = 'public' and c.relname = v_view
                  and c.relkind in ('v', 'm')) then
      for v_col in
        select column_name from information_schema.columns
         where table_schema = 'public' and table_name = v_view
      loop
        execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                       v_col.column_name, v_view);
      end loop;
      execute format('revoke all on table public.%I from public, anon, authenticated', v_view);
      execute format('grant select on public.%I to anon, authenticated', v_view);
    else
      raise notice 'view antiga % nao existe: nada a fazer.', v_view;
    end if;
  end loop;
end $$;

-- Funções administrativas antigas (corpo não auditado): reafirma o 03.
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
    'public.protect_profile_fields()',
    'public.protect_business_fields()',
    'public.protect_event_fields()'
  ] loop
    if to_regprocedure(v_sig) is not null then
      execute format('revoke all on function %s from public, anon, authenticated', v_sig);
    end if;
  end loop;
end $$;

-- Funções do app: só authenticated chama ação de ADM (que confere
-- is_admin() por dentro); is_admin/profile_is_active também para anon,
-- porque as políticas de leitura pública as chamam.
revoke all on function public.admin_block_user(uuid, text) from public, anon;
revoke all on function public.admin_unblock_user(uuid) from public, anon;
revoke all on function public.admin_review_business(uuid, text) from public, anon;
revoke all on function public.admin_remove_event(uuid, text) from public, anon;
revoke all on function public.admin_review_report(uuid, text) from public, anon;
revoke all on function public.am_i_admin() from public, anon;
revoke all on function public.is_admin() from public;
revoke all on function public.is_active_user() from public, anon;
revoke all on function public.profile_is_active(uuid) from public;
grant execute on function public.admin_block_user(uuid, text) to authenticated;
grant execute on function public.admin_unblock_user(uuid) to authenticated;
grant execute on function public.admin_review_business(uuid, text) to authenticated;
grant execute on function public.admin_remove_event(uuid, text) to authenticated;
grant execute on function public.admin_review_report(uuid, text) to authenticated;
grant execute on function public.am_i_admin() to authenticated;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.is_active_user() to authenticated;
grant execute on function public.profile_is_active(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. PostgREST: recarregar o cache de esquema (entregue no commit)
-- ---------------------------------------------------------------------------

notify pgrst, 'reload schema';

commit;

-- ---------------------------------------------------------------------------
-- 6. OPCIONAL, COMENTADO — só depois de ajustar o app (ver cabeçalho)
-- ---------------------------------------------------------------------------
-- Grant por coluna em profiles, sem email/role/blocked_*/updated_at:
--   revoke select on public.profiles from authenticated;
--   grant select (id, account_type, display_name, status, created_at)
--     on public.profiles to authenticated;
--   notify pgrst, 'reload schema';
-- Pré-requisitos: POST de perfil com ?select=id,account_type,display_name,
-- status; nenhum select=* em profiles no cliente; lista do ADM já usa
-- colunas explícitas e continua igual. Se a tela de ADM precisar de
-- e-mail/motivo de bloqueio depois disso, criar função security definer
-- gated por is_admin() em vez de reabrir o grant.
--
-- Privilégios padrão para objetos futuros (conferir a Q11 do 04b antes):
-- sem isto, tabela nova criada pelo SQL Editor pode nascer com grants
-- amplos para anon/authenticated e depender só do RLS. Com isto, tabela
-- nova nasce sem acesso de cliente e cada migração concede o mínimo —
-- inclusive as próximas deste projeto, que já concedem explicitamente.
--   alter default privileges for role postgres in schema public
--     revoke all on tables from anon, authenticated;
--   alter default privileges for role postgres in schema public
--     revoke all on sequences from anon, authenticated;
--   alter default privileges for role postgres in schema public
--     revoke execute on functions from public, anon, authenticated;
-- Atenção: vale só para objetos criados pelo papel postgres neste schema;
-- tabela criada pela interface do Supabase pode seguir outro papel e
-- continuar precisando de RLS + grants conferidos à mão.

-- Conferência final: uma linha, só contagens/booleanos, sem dado pessoal.
-- Esperado: colunas_diretas_ok=true, anon_em_profiles_reports=0,
-- anon_select_businesses_events=2, authenticated_select_nucleo=4,
-- tabelas_antigas_com_rls = tabelas_antigas_existentes,
-- escrita_anon_antigas=0.
select
  (exists (select 1 from information_schema.columns
            where table_schema = 'public' and table_name = 'businesses'
              and column_name = 'neighborhood')
   and exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'events'
                  and column_name in ('period', 'location_text')
                group by table_name having count(*) = 2))
    as colunas_diretas_ok,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee = 'anon'
      and table_name in ('profiles', 'reports'))
    as anon_em_profiles_reports,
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
      and c.relname in ('deals','promos','reviews','submissions',
                        'owner_claims','favorites','event_interests',
                        'promo_likes'))
    as tabelas_antigas_existentes,
  (select count(*) from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and c.relrowsecurity
      and c.relname in ('deals','promos','reviews','submissions',
                        'owner_claims','favorites','event_interests',
                        'promo_likes'))
    as tabelas_antigas_com_rls,
  (select count(*) from information_schema.role_table_grants
    where table_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')
      and table_name in ('deals','promos','reviews','submissions',
                          'owner_claims','favorites','event_interests',
                          'promo_likes','profiles','reports','businesses',
                          'events'))
    as escrita_anon_antigas;
