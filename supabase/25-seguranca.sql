-- Conecta Uruguaiana — SQL 25: reforço gratuito de segurança.
-- Idempotente. Não apaga usuários, conteúdo real, denúncias nem empresas.
-- Fecha auto-publicação/auto-aprovação, upload órfão de foto, vazamento de
-- contagens antigas, execução pública de triggers e disparo público do cron.

begin;

-- 1) Funções só de trigger não precisam ser chamáveis pela API.
revoke execute on function public.limitar_favoritos() from public, anon, authenticated;
revoke execute on function public.protect_age_band() from public, anon, authenticated;
revoke execute on function public.protect_business_visibility() from public, anon, authenticated;
revoke execute on function public.sync_account_blocked() from public, anon, authenticated;

-- 2) Usuário comum não altera campos de privilégio/bloqueio nem o e-mail.
create or replace function public.guard_profile_privileges()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if public.is_admin() then
    return new;
  end if;
  if new.role is distinct from old.role
     or new.is_active is distinct from old.is_active
     or new.status is distinct from old.status
     or new.account_blocked is distinct from old.account_blocked
     or new.email is distinct from old.email then
    raise exception 'campo protegido: alteração permitida só para administrador';
  end if;
  return new;
end;
$function$;
revoke execute on function public.guard_profile_privileges() from public, anon, authenticated;

-- 3) Dono não se auto-publica nem se auto-aprova editando pela API.
--    Também não edita linha já publicada/aprovada; admin continua podendo.
drop policy if exists events_update_own on public.events;
create policy events_update_own on public.events
  for update to authenticated
  using ((submitted_by = auth.uid()) or (organizer_id = auth.uid())
         or (owner_id = auth.uid()) or public.is_admin())
  with check (public.is_admin() or (
    ((submitted_by = auth.uid()) or (organizer_id = auth.uid()) or (owner_id = auth.uid()))
    and status in ('draft','pending_payment')));

drop policy if exists businesses_update_own on public.businesses;
create policy businesses_update_own on public.businesses
  for update to authenticated
  using ((submitted_by = auth.uid()) or (owner_id = auth.uid()) or public.is_admin())
  with check (public.is_admin() or (
    ((submitted_by = auth.uid()) or (owner_id = auth.uid()))
    and status in ('draft','pending','pending_payment')));

-- 4) Foto pendente: só conta ativa 18+ (ou admin), na própria pasta.
drop policy if exists fotos_pendentes_insert on storage.objects;
create policy fotos_pendentes_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'fotos-pendentes'
    and (storage.foldername(name))[1] = auth.uid()::text
    and (public.is_admin()
         or (public.is_active_user() and public.my_age_band() = '18+')));

-- 5) Contagens só de conteúdo público e visível para a faixa de quem lê.
create or replace view public.event_interest_counts as
select i.event_id,
       count(*) filter (where i.kind = 'vou')::integer as vou,
       count(*) filter (where i.kind = 'interesse')::integer as interesse,
       count(*)::integer as total
from public.event_interests i
join public.events e on e.id = i.event_id
where e.status = 'published'
  and public.can_see_age_rating(e.age_rating)
group by i.event_id;

create or replace view public.place_interest_counts as
select i.place_id,
       count(*) filter (where i.kind = 'vou')::integer as vou,
       count(*) filter (where i.kind = 'interesse')::integer as interesse,
       count(*)::integer as total
from public.place_interests i
join public.places p on p.id = i.place_id
where p.status = 'published'
  and public.can_see_age_rating(p.age_rating)
group by i.place_id;

grant select on public.event_interest_counts to anon, authenticated;
grant select on public.place_interest_counts to anon, authenticated;

-- Visões antigas sem filtro de moderação/idade não são usadas pelo app.
revoke select on public.place_rating_summary from public, anon, authenticated;
revoke select on public.promo_like_counts from public, anon, authenticated;

-- 6) Resumo do administrador: candidatos, bloqueados e tamanho do banco.
create or replace function public.admin_dashboard_summary()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'usuarios', (select count(*) from public.profiles),
    'usuarios_bloqueados', (select count(*) from public.profiles where status='blocked' or account_blocked),
    'encontros_publicados', (select count(*) from public.events where status='published'),
    'candidatos_pendentes', (select count(*) from public.event_candidates where status='pending'),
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
                + (select count(*) from public.place_interests),
    'banco_bytes', pg_database_size(current_database())
  );
end;
$function$;
revoke execute on function public.admin_dashboard_summary() from public, anon;
grant execute on function public.admin_dashboard_summary() to authenticated;

-- 7) Segredo interno do cron no Vault. O valor nasce e fica no servidor;
--    nunca aparece neste arquivo, no código público nem no chat.
do $do$
begin
  if not exists (select 1 from vault.secrets where name = 'conecta_cron_secret') then
    perform vault.create_secret(
      gen_random_uuid()::text || gen_random_uuid()::text,
      'conecta_cron_secret',
      'Segredo interno para o cron chamar as Edge Functions do Conecta Uruguaiana');
  end if;
end;
$do$;

create or replace function public.cron_secret_ok(p_secret text)
returns boolean
language sql
stable security definer
set search_path to 'public', 'vault'
as $function$
  select p_secret is not null
     and length(p_secret) >= 32
     and exists (
       select 1 from vault.decrypted_secrets s
       where s.name = 'conecta_cron_secret'
         and md5(s.decrypted_secret) = md5(p_secret));
$function$;
revoke execute on function public.cron_secret_ok(text) from public, anon, authenticated;
grant execute on function public.cron_secret_ok(text) to service_role;

-- Cron passa a mandar o segredo lido do Vault dentro do próprio SQL.
do $do$
declare
  v_job bigint;
begin
  select jobid into v_job from cron.job where jobname = 'bora-lembretes-push';
  if v_job is not null then
    perform cron.alter_job(v_job, command := $cmd$
      select net.http_post(
        url := 'https://obzwcqaqhpinawgcojpb.supabase.co/functions/v1/enviar-lembretes',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'conecta_cron_secret')),
        body := '{}'::jsonb);
    $cmd$);
  end if;

  select jobid into v_job from cron.job where jobname = 'conecta-coletar-eventos';
  if v_job is not null then
    perform cron.alter_job(v_job, command := $cmd$
      select net.http_post(
        url := 'https://obzwcqaqhpinawgcojpb.supabase.co/functions/v1/coletar-eventos',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'conecta_cron_secret')),
        body := '{}'::jsonb);
    $cmd$);
  end if;
end;
$do$;

-- 8) Limpeza semanal só de registros técnicos antigos (anti-spam/cron/push).
--    Não toca denúncias, usuários, conteúdo, empresas nem fotos.
select cron.schedule(
  'conecta-limpeza-tecnica',
  '17 3 * * 0',
  $cmd$
    delete from cron.job_run_details where start_time < now() - interval '30 days';
    delete from public.interest_actions where created_at < now() - interval '90 days';
    delete from public.photo_actions where created_at < now() - interval '90 days';
    delete from public.review_actions where created_at < now() - interval '90 days';
    delete from public.push_envios where enviado_at < now() - interval '180 days';
  $cmd$);

commit;

-- Verificação (sem expor segredo nem dado pessoal).
select
  (select count(*) from public.businesses where status='approved' and public_visible) as empresas_publicas,
  (select count(*) from public.events where status='published') as encontros_publicados,
  exists(select 1 from vault.secrets where name='conecta_cron_secret') as segredo_cron_no_vault,
  has_function_privilege('anon','public.cron_secret_ok(text)','execute') as anon_pode_testar_segredo,
  has_table_privilege('anon','public.place_rating_summary','select') as anon_le_resumo_antigo,
  (select count(*) from cron.job where active) as crons_ativos;
