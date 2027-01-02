-- Conecta Uruguaiana — 23: fotos reais com autorização e moderação
-- Envio só de conta 18+ (ou administrador), com declaração de autorização
-- e de que não há menor identificável. A foto é reduzida no aparelho e
-- fica num bucket PRIVADO (fotos-pendentes): ninguém vê antes da
-- aprovação. Ao aprovar, o administrador copia para o bucket público
-- app-images e a foto aparece no card com crédito. Limites de tamanho,
-- tipo e quantidade; denúncia de foto; apagar conta limpa a foto.
-- Idempotente e transacional; não apaga dado real.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Crédito e estado da foto também em lugares e encontros.
alter table public.places
  add column if not exists photo_credit text,
  add column if not exists photo_status text not null default 'none';
alter table public.events
  add column if not exists photo_credit text,
  add column if not exists photo_status text not null default 'none';

-- Buckets gratuitos do Supabase Storage (plano Free).
-- Pendentes: privado, até 600 KB, só imagem comum.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos-pendentes', 'fotos-pendentes', false, 614400,
        array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
  set public = false, file_size_limit = 614400,
      allowed_mime_types = array['image/jpeg','image/png','image/webp'];
-- Públicas aprovadas: leitura livre, escrita só do administrador.
update storage.buckets
   set file_size_limit = 614400,
       allowed_mime_types = array['image/jpeg','image/png','image/webp']
 where id = 'app-images';

-- Antes qualquer conta logada podia inserir no bucket público: fecha.
drop policy if exists app_images_business_insert on storage.objects;
drop policy if exists fotos_pendentes_insert on storage.objects;
drop policy if exists fotos_pendentes_select on storage.objects;
drop policy if exists fotos_pendentes_delete on storage.objects;
create policy fotos_pendentes_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'fotos-pendentes'
              and (storage.foldername(name))[1] = auth.uid()::text);
create policy fotos_pendentes_select on storage.objects
  for select to authenticated
  using (bucket_id = 'fotos-pendentes'
         and ((storage.foldername(name))[1] = auth.uid()::text
              or public.is_admin()));
create policy fotos_pendentes_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'fotos-pendentes'
         and ((storage.foldername(name))[1] = auth.uid()::text
              or public.is_admin()));

-- Envios de foto (metadados; o arquivo fica no bucket privado).
create table if not exists public.photo_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  target_kind text not null check (target_kind in ('business','place','event')),
  target_id text not null check (target_id ~ '^[A-Za-z0-9_-]{1,80}$'),
  target_name text not null default '',
  storage_path text not null unique,
  credit text not null check (char_length(btrim(credit)) between 2 and 100),
  authorization_declared boolean not null check (authorization_declared),
  no_minor_declared boolean not null check (no_minor_declared),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','removed')),
  public_url text,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists photo_submissions_pending_idx
  on public.photo_submissions (status, created_at);
create index if not exists photo_submissions_target_idx
  on public.photo_submissions (target_kind, target_id, status);
create unique index if not exists photo_submissions_one_pending_idx
  on public.photo_submissions (user_id, target_kind, target_id)
  where status = 'pending';

create table if not exists public.photo_actions (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists photo_actions_user_time_idx
  on public.photo_actions (user_id, created_at desc);

-- Arquivos públicos que perderam o vínculo (conta apagada, troca de
-- foto) e aguardam o administrador apagar o arquivo.
create table if not exists public.photo_cleanup (
  id uuid primary key default gen_random_uuid(),
  bucket text not null,
  path text not null,
  created_at timestamptz not null default now(),
  done_at timestamptz
);

alter table public.photo_submissions enable row level security;
alter table public.photo_actions enable row level security;
alter table public.photo_cleanup enable row level security;
revoke all on public.photo_submissions from public, anon, authenticated;
revoke all on public.photo_actions from public, anon, authenticated;
revoke all on public.photo_cleanup from public, anon, authenticated;

-- Alvo existe e pode receber foto de quem chama?
create or replace function public.photo_target_ok(p_kind text, p_id text)
returns boolean language plpgsql stable security definer
set search_path = public as $$
declare v_age smallint; v_nome text;
begin
  if p_kind = 'business' then
    select age_rating, name into v_age, v_nome from public.businesses
     where id::text = p_id and status = 'approved'
       and (public_visible or public.is_admin()
            or owner_id = auth.uid()
            or exists (select 1 from public.business_members m
                        where m.business_id = businesses.id
                          and m.user_id = auth.uid()));
  elsif p_kind = 'place' then
    select age_rating, name into v_age, v_nome from public.places
     where id = p_id and status in ('published','approved');
  elsif p_kind = 'event' then
    select age_rating, title into v_age, v_nome from public.events
     where id = p_id and status = 'published';
  else
    return false;
  end if;
  if not found then return false; end if;
  return public.can_see_age_rating(coalesce(v_age, 0)::smallint);
end $$;
revoke all on function public.photo_target_ok(text,text)
  from public, anon, authenticated;

create or replace function public.photo_target_name(p_kind text, p_id text)
returns text language sql stable security definer set search_path = public as $$
  select coalesce(
    (select name from public.businesses where id::text = p_id),
    (select name from public.places where id = p_id),
    (select title from public.events where id = p_id), '');
$$;
revoke all on function public.photo_target_name(text,text)
  from public, anon, authenticated;

-- Registrar o envio depois do upload no bucket privado.
create or replace function public.submit_photo(
  p_target_kind text, p_target_id text, p_storage_path text, p_credit text)
returns jsonb language plpgsql security definer
set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid();
  v_credit text := btrim(coalesce(p_credit, ''));
  v_n integer;
  v_obj record;
  v_id uuid;
begin
  if v_uid is null then raise exception 'foto_exige_login'; end if;
  if not public.is_active_user() then raise exception 'conta_bloqueada'; end if;
  if not public.is_admin()
     and coalesce(public.my_age_band(), '') <> '18+' then
    raise exception 'foto_somente_18';
  end if;
  if char_length(v_credit) not between 2 and 100
     or v_credit ~* '(https?://|www\.|[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,})'
     or length(regexp_replace(v_credit, '\D', '', 'g')) >= 8 then
    raise exception 'credito_invalido';
  end if;
  if p_storage_path is null
     or p_storage_path !~ ('^' || v_uid::text || '/[A-Za-z0-9-]{8,60}\.(jpg|png|webp)$') then
    raise exception 'arquivo_invalido';
  end if;
  select (metadata->>'size')::bigint as tamanho,
         metadata->>'mimetype' as tipo
    into v_obj
    from storage.objects
   where bucket_id = 'fotos-pendentes' and name = p_storage_path;
  if not found or coalesce(v_obj.tamanho, 0) > 614400
     or coalesce(v_obj.tipo, '') not in ('image/jpeg','image/png','image/webp') then
    raise exception 'arquivo_invalido';
  end if;
  if not public.photo_target_ok(p_target_kind, p_target_id) then
    raise exception 'local_indisponivel';
  end if;
  if not public.is_admin() then
    select count(*) into v_n from public.photo_actions
     where user_id = v_uid and created_at >= now() - interval '1 hour';
    if v_n >= 3 then raise exception 'limite_fotos_hora'; end if;
    select count(*) into v_n from public.photo_actions
     where user_id = v_uid and created_at >= now() - interval '1 day';
    if v_n >= 10 then raise exception 'limite_fotos_dia'; end if;
    select count(*) into v_n from public.photo_submissions
     where user_id = v_uid and status = 'pending';
    if v_n >= 3 then raise exception 'limite_fotos_pendentes'; end if;
  end if;
  insert into public.photo_submissions
    (user_id, target_kind, target_id, target_name, storage_path, credit,
     authorization_declared, no_minor_declared)
  values (v_uid, p_target_kind, p_target_id,
          public.photo_target_name(p_target_kind, p_target_id),
          p_storage_path, v_credit, true, true)
  returning id into v_id;
  insert into public.photo_actions (user_id) values (v_uid);
  return jsonb_build_object('id', v_id, 'status', 'pending');
exception when unique_violation then
  raise exception 'foto_ja_pendente';
end $$;
revoke all on function public.submit_photo(text,text,text,text)
  from public, anon;
grant execute on function public.submit_photo(text,text,text,text)
  to authenticated;

-- Fotos aprovadas visíveis (para o card e para denunciar a foto).
create or replace function public.public_photos()
returns table (id uuid, target_kind text, target_id text,
               public_url text, credit text)
language sql stable security definer set search_path = public as $$
  select p.id, p.target_kind, p.target_id, p.public_url, p.credit
    from public.photo_submissions p
   where p.status = 'approved' and p.public_url is not null
     and public.photo_target_ok(p.target_kind, p.target_id);
$$;
revoke all on function public.public_photos() from public;
grant execute on function public.public_photos() to anon, authenticated;

create or replace function public.my_photos()
returns table (id uuid, target_kind text, target_id text, target_name text,
               storage_path text, credit text, status text,
               public_url text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select id, target_kind, target_id, target_name, storage_path, credit,
         status, public_url, created_at
    from public.photo_submissions
   where user_id = auth.uid()
   order by created_at desc limit 50;
$$;
revoke all on function public.my_photos() from public, anon;
grant execute on function public.my_photos() to authenticated;

-- Retirar a própria foto (pendente ou aprovada). Devolve os caminhos
-- para o aparelho apagar os arquivos.
create or replace function public.delete_my_photo(p_photo uuid)
returns jsonb language plpgsql security definer
set search_path = public, pg_temp as $$
declare v_row public.photo_submissions;
begin
  select * into v_row from public.photo_submissions
   where id = p_photo and user_id = auth.uid();
  if not found then raise exception 'foto_nao_encontrada'; end if;
  if v_row.status = 'approved' then
    perform public.photo_clear_target(v_row.target_kind, v_row.target_id,
                                     v_row.public_url);
    if v_row.public_url is not null then
      insert into public.photo_cleanup (bucket, path)
      values ('app-images',
              regexp_replace(v_row.public_url, '^.*/app-images/', ''));
    end if;
  end if;
  delete from public.photo_submissions where id = p_photo;
  return jsonb_build_object('storage_path', v_row.storage_path,
                            'public_url', v_row.public_url);
end $$;
revoke all on function public.delete_my_photo(uuid) from public, anon;
grant execute on function public.delete_my_photo(uuid) to authenticated;

-- Limpar a foto do alvo se ela for a que está no card.
create or replace function public.photo_clear_target(
  p_kind text, p_id text, p_url text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_kind = 'business' then
    update public.businesses
       set photo_url = null, photo_credit = null, photo_status = 'none'
     where id::text = p_id and photo_url = p_url;
  elsif p_kind = 'place' then
    update public.places
       set photo_url = null, photo_credit = null, photo_status = 'none'
     where id = p_id and photo_url = p_url;
  elsif p_kind = 'event' then
    update public.events
       set photo_url = null, photo_credit = null, photo_status = 'none'
     where id = p_id and photo_url = p_url;
  end if;
end $$;
revoke all on function public.photo_clear_target(text,text,text)
  from public, anon, authenticated;

-- Fila do administrador.
create or replace function public.admin_pending_photos()
returns table (id uuid, target_kind text, target_id text, target_name text,
               storage_path text, credit text, author_name text,
               author_age_band text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  return query
    select p.id, p.target_kind, p.target_id, p.target_name, p.storage_path,
           p.credit, coalesce(pr.display_name, 'Sem nome'), pr.age_band,
           p.created_at
      from public.photo_submissions p
      left join public.profiles pr on pr.id = p.user_id
     where p.status = 'pending'
     order by p.created_at asc limit 50;
end $$;
revoke all on function public.admin_pending_photos() from public, anon;
grant execute on function public.admin_pending_photos() to authenticated;

-- Aprovar (com a URL pública já copiada pelo administrador) ou recusar.
-- Devolve a URL da foto anterior do alvo, para apagar o arquivo antigo.
create or replace function public.admin_moderate_photo(
  p_photo uuid, p_status text, p_public_url text default null)
returns jsonb language plpgsql security definer
set search_path = public, pg_temp as $$
declare
  v_row public.photo_submissions;
  v_anterior text;
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  if p_status not in ('approved','rejected') then
    raise exception 'estado_invalido';
  end if;
  select * into v_row from public.photo_submissions
   where id = p_photo and status = 'pending';
  if not found then raise exception 'foto_nao_pendente'; end if;
  if p_status = 'approved' then
    if coalesce(p_public_url, '') !~
       '^https://obzwcqaqhpinawgcojpb\.supabase\.co/storage/v1/object/public/app-images/[A-Za-z0-9/_.-]+$' then
      raise exception 'url_publica_invalida';
    end if;
    select public_url into v_anterior from public.photo_submissions
     where target_kind = v_row.target_kind and target_id = v_row.target_id
       and status = 'approved' and id <> p_photo
     order by reviewed_at desc nulls last limit 1;
    update public.photo_submissions
       set status = 'removed', updated_at = now()
     where target_kind = v_row.target_kind and target_id = v_row.target_id
       and status = 'approved' and id <> p_photo;
    if v_row.target_kind = 'business' then
      update public.businesses set photo_url = p_public_url,
        photo_credit = v_row.credit, photo_status = 'approved',
        image_url = p_public_url
       where id::text = v_row.target_id;
    elsif v_row.target_kind = 'place' then
      update public.places set photo_url = p_public_url,
        photo_credit = v_row.credit, photo_status = 'approved',
        image_url = p_public_url
       where id = v_row.target_id;
    else
      update public.events set photo_url = p_public_url,
        photo_credit = v_row.credit, photo_status = 'approved',
        image_url = p_public_url
       where id = v_row.target_id;
    end if;
  end if;
  update public.photo_submissions
     set status = p_status,
         public_url = case when p_status = 'approved'
                           then p_public_url else public_url end,
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   where id = p_photo;
  return jsonb_build_object('status', p_status,
                            'storage_path', v_row.storage_path,
                            'url_anterior', v_anterior);
end $$;
revoke all on function public.admin_moderate_photo(uuid,text,text)
  from public, anon;
grant execute on function public.admin_moderate_photo(uuid,text,text)
  to authenticated;

-- Remover foto aprovada (ex.: denúncia confirmada).
create or replace function public.admin_remove_photo(p_photo uuid)
returns jsonb language plpgsql security definer
set search_path = public, pg_temp as $$
declare v_row public.photo_submissions;
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  select * into v_row from public.photo_submissions where id = p_photo;
  if not found then raise exception 'foto_nao_encontrada'; end if;
  perform public.photo_clear_target(v_row.target_kind, v_row.target_id,
                                    v_row.public_url);
  update public.photo_submissions
     set status = 'removed', reviewed_by = auth.uid(),
         reviewed_at = now(), updated_at = now()
   where id = p_photo;
  return jsonb_build_object('storage_path', v_row.storage_path,
                            'public_url', v_row.public_url);
end $$;
revoke all on function public.admin_remove_photo(uuid) from public, anon;
grant execute on function public.admin_remove_photo(uuid) to authenticated;

-- Limpeza de arquivos órfãos pelo administrador.
create or replace function public.admin_photo_cleanup()
returns table (id uuid, bucket text, path text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  return query select c.id, c.bucket, c.path, c.created_at
    from public.photo_cleanup c where c.done_at is null
    order by c.created_at asc limit 50;
end $$;
revoke all on function public.admin_photo_cleanup() from public, anon;
grant execute on function public.admin_photo_cleanup() to authenticated;

create or replace function public.admin_photo_cleanup_done(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  update public.photo_cleanup set done_at = now() where id = p_id;
end $$;
revoke all on function public.admin_photo_cleanup_done(uuid) from public, anon;
grant execute on function public.admin_photo_cleanup_done(uuid) to authenticated;

-- Denúncia de foto aprovada pelo mesmo submit_report.
alter table public.reports drop constraint if exists reports_target_type_check;
alter table public.reports add constraint reports_target_type_check
  check (target_type in ('event','business','place','review','photo'));
create or replace function public.submit_report(
  p_target_type text, p_target_id text, p_reason text,
  p_details text default '')
returns uuid language plpgsql security definer
set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid(); v_id uuid; v_n integer;
  v_admin boolean := public.is_admin();
begin
  if v_uid is null then raise exception 'denúncia exige login'; end if;
  if not public.is_active_user() then
    raise exception 'conta bloqueada ou inativa não denuncia';
  end if;
  if p_target_type not in ('event','business','place','review','photo') then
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
  if p_target_type = 'photo' and not exists (
       select 1 from public.photo_submissions p
        where p.id::text = p_target_id and p.status = 'approved'
          and p.user_id <> v_uid
          and public.photo_target_ok(p.target_kind, p.target_id)) then
    raise exception 'foto_indisponivel';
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

-- Resumo do administrador com fotos.
create or replace function public.admin_dashboard_summary()
returns jsonb language plpgsql stable security definer
set search_path = public as $$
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
    'fotos_pendentes', (select count(*) from public.photo_submissions where status='pending'),
    'fotos_aprovadas', (select count(*) from public.photo_submissions where status='approved'),
    'favoritos', (select count(*) from public.favorites),
    'interesses', (select count(*) from public.event_interests)
                + (select count(*) from public.place_interests)
  );
end $$;

commit;

-- Verificação (somente leitura de contagens).
select (select count(*) from storage.buckets where id='fotos-pendentes' and not public) as bucket_privado,
       (select count(*) from public.photo_submissions) as fotos,
       (select count(*) from pg_policies where schemaname='storage'
          and policyname like 'fotos_pendentes%') as politicas_pendentes,
       (select count(*) from pg_policies where schemaname='storage'
          and policyname='app_images_business_insert') as insercao_publica_antiga;
