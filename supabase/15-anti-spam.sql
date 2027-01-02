-- Bora, Uruguaiana! — 15: anti-spam e limites de abuso
-- Aditivo, transacional e idempotente. Não apaga dado real.
-- Administrador (is_admin) e operações internas sem auth.uid() ficam isentos.
--
-- Limites (conta comum):
--   denúncias: 5/hora, 10/dia; mesmo alvo em 24h devolve a existente
--              (abuso_menor eleva a existente para prioridade máxima);
--   interesses: 30 ações/minuto e 300/dia (insert/update/delete somados);
--   rolês/anúncios: 5 criações/dia; empresas: 3 criações/dia.
-- Erros levam códigos estáveis (limite_*) para o cliente traduzir.

begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Registro privado das ações de interesse (só para contar ritmo).
create table if not exists public.interest_actions (
  id bigint generated always as identity primary key,
  user_id uuid not null,
  created_at timestamptz not null default now()
);
create index if not exists interest_actions_user_time_idx
  on public.interest_actions (user_id, created_at desc);
alter table public.interest_actions enable row level security;
revoke all on public.interest_actions from public, anon, authenticated;

create or replace function public.guard_interest_rate()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := coalesce(auth.uid(),
    case when tg_op = 'DELETE' then old.user_id else new.user_id end);
  v_min integer;
  v_dia integer;
begin
  if auth.uid() is null or public.is_admin() then
    return coalesce(new, old);
  end if;
  select count(*) into v_min from public.interest_actions
   where user_id = v_uid and created_at >= now() - interval '1 minute';
  if v_min >= 30 then
    raise exception 'limite_interesses_minuto: muitas marcações em pouco tempo';
  end if;
  select count(*) into v_dia from public.interest_actions
   where user_id = v_uid and created_at >= now() - interval '1 day';
  if v_dia >= 300 then
    raise exception 'limite_interesses_dia: limite diário de marcações atingido';
  end if;
  insert into public.interest_actions (user_id) values (v_uid);
  -- Limpeza oportunista do próprio registro antigo (não é dado do usuário).
  delete from public.interest_actions
   where user_id = v_uid and created_at < now() - interval '2 days';
  return coalesce(new, old);
end;
$$;
revoke all on function public.guard_interest_rate() from public, anon, authenticated;

drop trigger if exists guard_interest_rate_event on public.event_interests;
create trigger guard_interest_rate_event
  before insert or update or delete on public.event_interests
  for each row execute function public.guard_interest_rate();
drop trigger if exists guard_interest_rate_place on public.place_interests;
create trigger guard_interest_rate_place
  before insert or update or delete on public.place_interests
  for each row execute function public.guard_interest_rate();

-- Criação de rolês/anúncios e empresas.
create or replace function public.guard_creation_rate()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_n integer;
begin
  if v_uid is null or public.is_admin() then
    return new;
  end if;
  if tg_table_name = 'events' then
    select count(*) into v_n from public.events
     where coalesce(created_by, submitted_by, owner_id, organizer_id) = v_uid
       and created_at >= now() - interval '1 day';
    if v_n >= 5 then
      raise exception 'limite_roles_dia: limite diário de rolês/anúncios atingido';
    end if;
  elsif tg_table_name = 'businesses' then
    select count(*) into v_n from public.businesses
     where coalesce(owner_id, submitted_by) = v_uid
       and created_at >= now() - interval '1 day';
    if v_n >= 3 then
      raise exception 'limite_empresas_dia: limite diário de empresas atingido';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.guard_creation_rate() from public, anon, authenticated;

drop trigger if exists guard_creation_rate_events on public.events;
create trigger guard_creation_rate_events
  before insert on public.events
  for each row execute function public.guard_creation_rate();
drop trigger if exists guard_creation_rate_businesses on public.businesses;
create trigger guard_creation_rate_businesses
  before insert on public.businesses
  for each row execute function public.guard_creation_rate();

-- Denúncias: mesma função do 08, com hora + mesmo alvo em 24h + admin isento.
create or replace function public.submit_report(
  p_target_type text,
  p_target_id text,
  p_reason text,
  p_details text default ''
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_n integer;
  v_admin boolean := public.is_admin();
begin
  if v_uid is null then
    raise exception 'denúncia exige login';
  end if;
  if not public.is_active_user() then
    raise exception 'conta bloqueada ou inativa não denuncia';
  end if;
  if p_target_type not in ('event', 'business', 'place') then
    raise exception 'tipo de alvo inválido';
  end if;
  if p_target_id is null or p_target_id !~ '^[A-Za-z0-9_-]{1,80}$' then
    raise exception 'alvo inválido';
  end if;
  if p_reason not in ('golpe', 'falso', 'abuso_menor', 'dado_pessoal',
                      'horario_errado', 'outro') then
    raise exception 'motivo inválido';
  end if;

  -- Mesmo alvo, mesma pessoa, denúncia aberta nas últimas 24h: não duplica.
  select id into v_id from public.reports
   where reporter_id = v_uid and target_type = p_target_type
     and target_id = p_target_id and status in ('open', 'reviewing')
     and created_at >= now() - interval '1 day'
   order by created_at desc limit 1;
  if v_id is not null then
    if p_reason = 'abuso_menor' then
      update public.reports
         set priority = 'maxima', reason = 'abuso_menor',
             details = left(coalesce(nullif(p_details, ''), details), 500)
       where id = v_id;
    end if;
    return v_id;
  end if;

  if not v_admin then
    select count(*) into v_n from public.reports
     where reporter_id = v_uid and created_at >= now() - interval '1 hour';
    if v_n >= 5 then
      raise exception 'limite_denuncias_hora: muitas denúncias em pouco tempo';
    end if;
    select count(*) into v_n from public.reports
     where reporter_id = v_uid and created_at >= now() - interval '1 day';
    if v_n >= 10 then
      raise exception 'limite_denuncias_dia: limite diário de denúncias atingido';
    end if;
  end if;

  insert into public.reports (reporter_id, target_type, target_id, reason,
                              details, status, priority)
  values (v_uid, p_target_type, p_target_id, p_reason,
          left(coalesce(p_details, ''), 500), 'open',
          case when p_reason = 'abuso_menor' then 'maxima' else 'normal' end)
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.submit_report(text, text, text, text)
  from public, anon;
grant execute on function public.submit_report(text, text, text, text)
  to authenticated;
revoke insert on public.reports from anon, authenticated;

select
  to_regclass('public.interest_actions') is not null as registro_interesses,
  (select count(*) from pg_trigger
    where tgname like 'guard_%_rate%' and not tgisinternal) as gatilhos,
  has_function_privilege('anon',
    'public.submit_report(text,text,text,text)', 'execute') as anon_denuncia,
  has_function_privilege('authenticated',
    'public.submit_report(text,text,text,text)', 'execute') as auth_denuncia,
  has_table_privilege('authenticated', 'public.interest_actions', 'select')
    as auth_le_registro,
  (select count(*) from public.reports where status = 'open')
    as denuncias_abertas;

commit;
notify pgrst, 'reload schema';
