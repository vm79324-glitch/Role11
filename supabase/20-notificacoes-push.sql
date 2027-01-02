-- 20 — Notificações Web Push gratuitas (assinaturas + envio agendado)
-- Chave privada VAPID fica no Supabase Vault (nome: vapid_private_key),
-- nunca neste arquivo nem no código público. Só a pública vai ao cliente.
-- Idempotente. Não apaga dados reais.

create table if not exists public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.push_envios (
  user_id uuid not null references auth.users(id) on delete cascade,
  event_id text not null,
  dia date not null,
  enviado_at timestamptz not null default now(),
  primary key (user_id, event_id, dia)
);

alter table public.push_subscriptions enable row level security;
alter table public.push_envios enable row level security;

drop policy if exists push_subscriptions_propria on public.push_subscriptions;
create policy push_subscriptions_propria on public.push_subscriptions
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- push_envios: sem política para cliente; só service_role (ignora RLS).

revoke all on public.push_subscriptions from anon;
grant select, insert, update, delete on public.push_subscriptions to authenticated;
revoke all on public.push_envios from anon, authenticated;

-- Lembretes devidos: encontro marcado "vou", hoje ou amanhã (Uruguaiana),
-- respeitando faixa etária, no máximo 1 envio por encontro/dia/pessoa.
create or replace function public.push_lembretes_devidos()
returns table (
  user_id uuid, event_id text, titulo text, quando text,
  endpoint text, p256dh text, auth text
)
language sql security definer set search_path = public as $$
  select ei.user_id, e.id, e.title,
    case when (e.starts_at at time zone 'America/Sao_Paulo')::date
              = (now() at time zone 'America/Sao_Paulo')::date
         then 'hoje' else 'amanhã' end,
    ps.endpoint, ps.p256dh, ps.auth
  from public.event_interests ei
  join public.events e on e.id = ei.event_id
  join public.profiles p on p.id = ei.user_id
  join public.push_subscriptions ps on ps.user_id = ei.user_id
  where ei.kind = 'vou'
    and e.status = 'published'
    and e.starts_at is not null
    and (e.starts_at at time zone 'America/Sao_Paulo')::date
        between (now() at time zone 'America/Sao_Paulo')::date
            and (now() at time zone 'America/Sao_Paulo')::date + 1
    and coalesce(e.ends_at, e.starts_at) >= now() - interval '1 day'
    and coalesce(p.account_blocked, false) = false
    and case
          when coalesce(e.age_rating, 0) >= 16 then p.age_band = '18+'
          else p.age_band in ('14-17', '18+')
        end
    and not exists (
      select 1 from public.push_envios pe
      where pe.user_id = ei.user_id and pe.event_id = e.id
        and pe.dia = (now() at time zone 'America/Sao_Paulo')::date
    )
  limit 500;
$$;

create or replace function public.push_registrar_envio(p_user uuid, p_event text)
returns void language sql security definer set search_path = public as $$
  insert into public.push_envios (user_id, event_id, dia)
  values (p_user, p_event, (now() at time zone 'America/Sao_Paulo')::date)
  on conflict do nothing;
$$;

create or replace function public.push_remover_assinatura(p_endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from public.push_subscriptions where endpoint = p_endpoint;
$$;

-- Chave privada só para o enviador (service_role), lida do Vault.
create or replace function public.push_vapid_privada()
returns text language sql security definer set search_path = public, vault as $$
  select decrypted_secret from vault.decrypted_secrets
  where name = 'vapid_private_key' limit 1;
$$;

revoke all on function public.push_lembretes_devidos() from public, anon, authenticated;
revoke all on function public.push_registrar_envio(uuid, text) from public, anon, authenticated;
revoke all on function public.push_remover_assinatura(text) from public, anon, authenticated;
revoke all on function public.push_vapid_privada() from public, anon, authenticated;
grant execute on function public.push_lembretes_devidos() to service_role;
grant execute on function public.push_registrar_envio(uuid, text) to service_role;
grant execute on function public.push_remover_assinatura(text) to service_role;
grant execute on function public.push_vapid_privada() to service_role;

-- Agendamento gratuito: pg_cron + pg_net chamam a Edge Function
-- "enviar-lembretes" 2x ao dia. O job nasce DESATIVADO até a função
-- ser publicada; ativar com: select cron.alter_job(jobid, active := true)
-- from cron.job where jobname = 'bora-lembretes-push';
do $$
begin
  begin
    create extension if not exists pg_cron;
    create extension if not exists pg_net;
  exception when others then
    raise notice 'pg_cron/pg_net indisponíveis agora: %', sqlerrm;
  end;
  if exists (select 1 from pg_extension where extname = 'pg_cron')
     and exists (select 1 from pg_extension where extname = 'pg_net')
     and not exists (select 1 from cron.job where jobname = 'bora-lembretes-push') then
    perform cron.schedule('bora-lembretes-push', '0 12,21 * * *', $cron$
      select net.http_post(
        url := 'https://obzwcqaqhpinawgcojpb.supabase.co/functions/v1/enviar-lembretes',
        headers := jsonb_build_object('Content-Type', 'application/json'),
        body := '{}'::jsonb
      );
    $cron$);
    perform cron.alter_job(jobid, active := false)
      from cron.job where jobname = 'bora-lembretes-push';
  end if;
end $$;

select
  (select count(*) from public.push_subscriptions) as assinaturas,
  exists (select 1 from vault.decrypted_secrets where name = 'vapid_private_key') as vapid_no_vault,
  exists (select 1 from pg_extension where extname = 'pg_cron') as pg_cron,
  exists (select 1 from pg_extension where extname = 'pg_net') as pg_net;
