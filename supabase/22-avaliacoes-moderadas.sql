-- Conecta Uruguaiana — 22: avaliações simples e moderadas
-- Estrelas 1–5 + comentário curto opcional para empresa ATIVADA,
-- ponto turístico e arredores. A avaliação inteira (estrela e texto)
-- fica pendente até o administrador aprovar; só aprovada entra na
-- média e aparece. Editar volta para pendente. Autor público sem
-- nome, sem contato e sem link de perfil (proteção de menores).
-- Idempotente e transacional; não apaga dado real.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Amplia a tabela antiga reviews (só lugares, vazia) para os dois alvos.
alter table public.reviews
  add column if not exists target_kind text,
  add column if not exists target_id text,
  add column if not exists status text not null default 'pending',
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists reviewed_at timestamptz,
  add column if not exists updated_at timestamptz not null default now();
update public.reviews
   set target_kind = 'place', target_id = place_id
 where target_kind is null and place_id is not null;
alter table public.reviews alter column place_id drop not null;
alter table public.reviews alter column comment set default '';
update public.reviews set comment = '' where comment is null;
alter table public.reviews alter column comment set not null;

do $$ begin
  if not exists (select 1 from pg_constraint where conname='reviews_target_kind_check' and conrelid='public.reviews'::regclass) then
    alter table public.reviews add constraint reviews_target_kind_check
      check (target_kind in ('business','place'));
  end if;
  if not exists (select 1 from pg_constraint where conname='reviews_target_id_check' and conrelid='public.reviews'::regclass) then
    alter table public.reviews add constraint reviews_target_id_check
      check (target_id ~ '^[A-Za-z0-9_-]{1,80}$');
  end if;
  if not exists (select 1 from pg_constraint where conname='reviews_status_check' and conrelid='public.reviews'::regclass) then
    alter table public.reviews add constraint reviews_status_check
      check (status in ('pending','approved','rejected'));
  end if;
  if not exists (select 1 from pg_constraint where conname='reviews_comment_check' and conrelid='public.reviews'::regclass) then
    alter table public.reviews add constraint reviews_comment_check
      check (char_length(comment) <= 280);
  end if;
end $$;
create unique index if not exists reviews_user_target_uidx
  on public.reviews (user_id, target_kind, target_id);
create index if not exists reviews_public_idx
  on public.reviews (target_kind, target_id, status, created_at desc);
create index if not exists reviews_pending_idx
  on public.reviews (status, created_at);

-- Registro privado anti-spam (envios e edições contam).
create table if not exists public.review_actions (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists review_actions_user_time_idx
  on public.review_actions (user_id, created_at desc);
alter table public.review_actions enable row level security;
revoke all on public.review_actions from public, anon, authenticated;

-- Cliente não lê nem escreve direto: só pelas funções abaixo, que
-- nunca devolvem user_id/e-mail de outra pessoa.
alter table public.reviews enable row level security;
revoke all on public.reviews from public, anon, authenticated;
drop policy if exists reviews_select_public on public.reviews;
drop policy if exists reviews_insert_own on public.reviews;
drop policy if exists reviews_update_own on public.reviews;
drop policy if exists reviews_delete_own on public.reviews;

-- Alvo válido e visível para quem chama (idade incluída)?
create or replace function public.review_target_ok(p_kind text, p_id text)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare v_age smallint;
begin
  if p_kind = 'business' then
    select age_rating into v_age from public.businesses
     where id::text = p_id and status = 'approved' and public_visible;
  elsif p_kind = 'place' then
    select age_rating into v_age from public.places
     where id = p_id and status in ('published','approved');
  else
    return false;
  end if;
  if not found then return false; end if;
  return public.can_see_age_rating(coalesce(v_age, 0)::smallint);
end $$;
revoke all on function public.review_target_ok(text,text) from public, anon, authenticated;

-- Enviar ou editar a própria avaliação (1 por pessoa/local).
create or replace function public.submit_review(
  p_target_kind text, p_target_id text, p_rating integer, p_comment text default '')
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid();
  v_comment text := btrim(coalesce(p_comment, ''));
  v_n integer;
  v_row public.reviews;
begin
  if v_uid is null then raise exception 'avaliacao_exige_login'; end if;
  if not public.is_active_user() then raise exception 'conta_bloqueada'; end if;
  if coalesce(public.my_age_band(), '') not in ('14-17','18+') then
    raise exception 'idade_nao_declarada';
  end if;
  if p_rating is null or p_rating not between 1 and 5 then
    raise exception 'nota_invalida';
  end if;
  if char_length(v_comment) > 280 then raise exception 'comentario_longo'; end if;
  -- Sem link, e-mail ou telefone no comentário (contato privado fora).
  if v_comment ~* '(https?://|www\.|[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,})'
     or length(regexp_replace(v_comment, '\D', '', 'g')) >= 8 then
    raise exception 'comentario_com_contato';
  end if;
  if not public.review_target_ok(p_target_kind, p_target_id) then
    raise exception 'local_indisponivel';
  end if;
  if not public.is_admin() then
    select count(*) into v_n from public.review_actions
     where user_id = v_uid and created_at >= now() - interval '1 hour';
    if v_n >= 3 then raise exception 'limite_avaliacoes_hora'; end if;
    select count(*) into v_n from public.review_actions
     where user_id = v_uid and created_at >= now() - interval '1 day';
    if v_n >= 10 then raise exception 'limite_avaliacoes_dia'; end if;
  end if;
  insert into public.review_actions (user_id) values (v_uid);
  delete from public.review_actions
   where user_id = v_uid and created_at < now() - interval '2 days';

  insert into public.reviews (user_id, target_kind, target_id, place_id,
                              rating, comment, status, reviewed_by, reviewed_at)
  values (v_uid, p_target_kind, p_target_id,
          case when p_target_kind = 'place' then p_target_id end,
          p_rating, v_comment, 'pending', null, null)
  on conflict (user_id, target_kind, target_id) do update
     set rating = excluded.rating, comment = excluded.comment,
         status = 'pending', reviewed_by = null, reviewed_at = null,
         updated_at = now()
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'target_kind', v_row.target_kind,
    'target_id', v_row.target_id, 'rating', v_row.rating,
    'comment', v_row.comment, 'status', v_row.status);
end $$;
revoke all on function public.submit_review(text,text,integer,text) from public, anon;
grant execute on function public.submit_review(text,text,integer,text) to authenticated;

create or replace function public.delete_my_review(p_target_kind text, p_target_id text)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  if auth.uid() is null then raise exception 'avaliacao_exige_login'; end if;
  delete from public.reviews
   where user_id = auth.uid() and target_kind = p_target_kind and target_id = p_target_id;
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;
revoke all on function public.delete_my_review(text,text) from public, anon;
grant execute on function public.delete_my_review(text,text) to authenticated;

create or replace function public.my_reviews()
returns table (id uuid, target_kind text, target_id text, rating integer,
               comment text, status text, created_at timestamptz, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select id, target_kind, target_id, rating, comment, status, created_at, updated_at
    from public.reviews where user_id = auth.uid()
   order by updated_at desc limit 500;
$$;
revoke all on function public.my_reviews() from public, anon;
grant execute on function public.my_reviews() to authenticated;

-- Média e quantidade: só aprovadas, só alvo visível e permitido à idade.
create or replace function public.public_review_summary()
returns table (target_kind text, target_id text, media numeric, quantidade bigint)
language sql stable security definer set search_path = public as $$
  select r.target_kind, r.target_id,
         round(avg(r.rating)::numeric, 1), count(*)
    from public.reviews r
   where r.status = 'approved'
     and public.review_target_ok(r.target_kind, r.target_id)
   group by r.target_kind, r.target_id;
$$;
revoke all on function public.public_review_summary() from public;
grant execute on function public.public_review_summary() to anon, authenticated;

-- Comentários aprovados de um local, sem identificar o autor.
create or replace function public.public_reviews(p_target_kind text, p_target_id text)
returns table (id uuid, rating integer, comment text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.review_target_ok(p_target_kind, p_target_id) then return; end if;
  return query
    select r.id, r.rating, r.comment, r.created_at
      from public.reviews r
     where r.target_kind = p_target_kind and r.target_id = p_target_id
       and r.status = 'approved'
     order by r.created_at desc limit 50;
end $$;
revoke all on function public.public_reviews(text,text) from public;
grant execute on function public.public_reviews(text,text) to anon, authenticated;

-- Fila do administrador e decisão.
create or replace function public.admin_pending_reviews()
returns table (id uuid, target_kind text, target_id text, target_name text,
               rating integer, comment text, author_name text,
               author_age_band text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'apenas_administrador' using errcode='42501'; end if;
  return query
    select r.id, r.target_kind, r.target_id,
           coalesce(b.name, p.name, r.target_id),
           r.rating, r.comment,
           coalesce(nullif(pr.display_name,''), 'Sem nome'),
           pr.age_band, r.created_at
      from public.reviews r
      left join public.businesses b
        on r.target_kind='business' and b.id::text = r.target_id
      left join public.places p
        on r.target_kind='place' and p.id = r.target_id
      left join public.profiles pr on pr.id = r.user_id
     where r.status = 'pending'
     order by r.created_at asc limit 100;
end $$;
revoke all on function public.admin_pending_reviews() from public, anon;
grant execute on function public.admin_pending_reviews() to authenticated;

create or replace function public.admin_moderate_review(p_review uuid, p_status text)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  if not public.is_admin() then raise exception 'apenas_administrador' using errcode='42501'; end if;
  if p_status not in ('approved','rejected') then raise exception 'status_invalido'; end if;
  update public.reviews
     set status = p_status, reviewed_by = auth.uid(), reviewed_at = now(),
         updated_at = now()
   where id = p_review;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'avaliacao_nao_encontrada'; end if;
  return true;
end $$;
revoke all on function public.admin_moderate_review(uuid,text) from public, anon;
grant execute on function public.admin_moderate_review(uuid,text) to authenticated;

-- Denúncia de comentário: mesmo submit_report, alvo novo 'review'
-- (só avaliação aprovada e visível pode ser denunciada).
create or replace function public.submit_report(
  p_target_type text, p_target_id text, p_reason text, p_details text default '')
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid(); v_id uuid; v_n integer;
  v_admin boolean := public.is_admin();
begin
  if v_uid is null then raise exception 'denúncia exige login'; end if;
  if not public.is_active_user() then
    raise exception 'conta bloqueada ou inativa não denuncia';
  end if;
  if p_target_type not in ('event','business','place','review') then
    raise exception 'tipo de alvo inválido';
  end if;
  if p_target_id is null or p_target_id !~ '^[A-Za-z0-9_-]{1,80}$' then
    raise exception 'alvo inválido';
  end if;
  if p_reason not in ('golpe','falso','abuso_menor','dado_pessoal',
                      'horario_errado','outro') then
    raise exception 'motivo inválido';
  end if;
  if p_target_type = 'review' and not exists (
       select 1 from public.reviews r
        where r.id::text = p_target_id and r.status = 'approved'
          and r.user_id <> v_uid
          and public.review_target_ok(r.target_kind, r.target_id)) then
    raise exception 'comentario_indisponivel';
  end if;
  select id into v_id from public.reports
   where reporter_id = v_uid and target_type = p_target_type
     and target_id = p_target_id and status in ('open','reviewing')
     and created_at >= now() - interval '1 day'
   order by created_at desc limit 1;
  if v_id is not null then
    if p_reason = 'abuso_menor' then
      update public.reports
         set priority='maxima', reason='abuso_menor',
             details = left(coalesce(nullif(p_details,''), details), 500)
       where id = v_id;
    end if;
    return v_id;
  end if;
  if not v_admin then
    select count(*) into v_n from public.reports
     where reporter_id = v_uid and created_at >= now() - interval '1 hour';
    if v_n >= 5 then raise exception 'limite_denuncias_hora: muitas denúncias em pouco tempo'; end if;
    select count(*) into v_n from public.reports
     where reporter_id = v_uid and created_at >= now() - interval '1 day';
    if v_n >= 10 then raise exception 'limite_denuncias_dia: limite diário de denúncias atingido'; end if;
  end if;
  insert into public.reports (reporter_id, target_type, target_id, reason,
                              details, status, priority)
  values (v_uid, p_target_type, p_target_id, p_reason,
          left(coalesce(p_details,''), 500), 'open',
          case when p_reason='abuso_menor' then 'maxima' else 'normal' end)
  returning id into v_id;
  return v_id;
end $$;
revoke all on function public.submit_report(text,text,text,text) from public, anon;
grant execute on function public.submit_report(text,text,text,text) to authenticated;
revoke insert on public.reports from anon, authenticated;

-- Resumo do administrador ganha as avaliações.
create or replace function public.admin_dashboard_summary()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'usuarios', (select count(*) from public.profiles),
    'usuarios_bloqueados', (select count(*) from public.profiles where status='blocked' or account_blocked),
    'encontros_publicados', (select count(*) from public.events where status='published'),
    'empresas_ocultas', (select count(*) from public.businesses where status='approved' and not public_visible),
    'empresas_ativas', (select count(*) from public.businesses where status='approved' and public_visible),
    'empresas_pendentes', (select count(*) from public.businesses where status='pending'),
    'denuncias_abertas', (select count(*) from public.reports where status in ('open','reviewing')),
    'denuncias_prioritarias', (select count(*) from public.reports
      where status in ('open','reviewing')
        and (reason='abuso_menor' or priority in ('maxima','alta','high','urgent'))),
    'avaliacoes_pendentes', (select count(*) from public.reviews where status='pending'),
    'avaliacoes_aprovadas', (select count(*) from public.reviews where status='approved'),
    'favoritos', (select count(*) from public.favorites),
    'interesses', (select count(*) from public.event_interests)
                + (select count(*) from public.place_interests)
  );
end $$;
revoke all on function public.admin_dashboard_summary() from public, anon;
grant execute on function public.admin_dashboard_summary() to authenticated;

-- Conferência final.
select
  to_regprocedure('public.submit_review(text,text,integer,text)') is not null as enviar_existe,
  has_function_privilege('anon','public.submit_review(text,text,integer,text)','execute') as anon_envia,
  has_function_privilege('authenticated','public.submit_review(text,text,integer,text)','execute') as auth_envia,
  has_function_privilege('anon','public.public_review_summary()','execute') as anon_media,
  has_function_privilege('anon','public.admin_pending_reviews()','execute') as anon_fila,
  has_table_privilege('authenticated','public.reviews','select') as auth_le_direto,
  has_table_privilege('anon','public.reviews','select') as anon_le_direto,
  (select count(*) from public.reviews) as avaliacoes_total,
  (select count(*) from public.reviews where status='pending') as pendentes,
  (select count(*) from public.businesses where status='approved' and public_visible) as empresas_visiveis;

commit;
notify pgrst, 'reload schema';
