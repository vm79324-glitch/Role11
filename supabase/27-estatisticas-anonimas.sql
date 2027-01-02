-- 27: estatísticas simples e anônimas por empresa ativada/local.
-- Só números agregados por dia: visualização, ligar, rota e compartilhar.
-- Nenhum dado pessoal: sem usuário, sem IP, sem localização, sem aparelho.
-- Favoritos e avaliações aprovadas entram como contagem agregada na leitura.
-- Administrador vê tudo; empresa só a própria (owner_id = conta logada).

begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table if not exists public.card_stats_daily (
  day date not null default (now() at time zone 'America/Sao_Paulo')::date,
  target_kind text not null check (target_kind in ('business','place')),
  target_id text not null check (char_length(target_id) between 1 and 80),
  metric text not null check (metric in ('view','call','route','share')),
  total bigint not null default 0 check (total >= 0),
  primary key (day, target_kind, target_id, metric)
);
alter table public.card_stats_daily enable row level security;
revoke all on public.card_stats_daily from anon, authenticated;

-- Registra 1 toque anônimo. Só conteúdo público conta: empresa aprovada e
-- ativada (public_visible) ou lugar publicado. Teto diário por métrica
-- contra abuso; o cliente também deduplica por sessão. Retorna false sem
-- erro para alvo inválido/oculto, para não revelar empresa oculta.
create or replace function public.record_card_stat(
  p_target_kind text, p_target_id text, p_metric text)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_ok boolean := false;
  v_day date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  if p_metric not in ('view','call','route','share') then return false; end if;
  if p_target_kind = 'business' then
    select exists (select 1 from public.businesses
      where id::text = p_target_id and status = 'approved' and public_visible)
      into v_ok;
  elsif p_target_kind = 'place' then
    select exists (select 1 from public.places
      where id = p_target_id and status = 'published')
      into v_ok;
  else
    return false;
  end if;
  if not v_ok then return false; end if;
  insert into public.card_stats_daily(day, target_kind, target_id, metric, total)
  values (v_day, p_target_kind, p_target_id, p_metric, 1)
  on conflict (day, target_kind, target_id, metric)
  do update set total = least(public.card_stats_daily.total + 1, 10000);
  return true;
end $$;
revoke all on function public.record_card_stat(text,text,text) from public;
grant execute on function public.record_card_stat(text,text,text)
  to anon, authenticated;

-- Leitura agregada compartilhada (admin e empresa usam o mesmo formato).
create or replace function public.card_stats_rows(p_days integer)
returns table (
  target_kind text, target_id text, name text, public_visible boolean,
  views bigint, calls bigint, routes bigint, shares bigint,
  favorites bigint, reviews bigint, rating numeric)
language sql security definer set search_path = public as $$
  with periodo as (
    select greatest(1, least(coalesce(p_days, 30), 365)) as dias
  ), alvos as (
    select 'business'::text as kind, b.id::text as id, b.name,
           b.public_visible as visivel, b.owner_id
      from public.businesses b where b.status = 'approved'
    union all
    select 'place', p.id, p.name, true, null::uuid
      from public.places p where p.status = 'published'
  )
  select a.kind, a.id, a.name, a.visivel,
    coalesce(sum(s.total) filter (where s.metric = 'view'), 0),
    coalesce(sum(s.total) filter (where s.metric = 'call'), 0),
    coalesce(sum(s.total) filter (where s.metric = 'route'), 0),
    coalesce(sum(s.total) filter (where s.metric = 'share'), 0),
    (select count(*) from public.favorites f
      where f.target_kind = a.kind and f.target_id = a.id),
    (select count(*) from public.reviews r
      where r.target_kind = a.kind and r.target_id = a.id
        and r.status = 'approved'),
    (select round(avg(r.rating)::numeric, 1) from public.reviews r
      where r.target_kind = a.kind and r.target_id = a.id
        and r.status = 'approved')
  from alvos a
  left join public.card_stats_daily s
    on s.target_kind = a.kind and s.target_id = a.id
   and s.day > (now() at time zone 'America/Sao_Paulo')::date
       - (select dias from periodo)
  where public.is_admin()
     or (a.kind = 'business' and a.owner_id = auth.uid())
  group by a.kind, a.id, a.name, a.visivel
  order by 5 desc, a.name;
$$;
revoke all on function public.card_stats_rows(integer) from public, anon, authenticated;

create or replace function public.admin_card_stats(p_days integer default 30)
returns table (
  target_kind text, target_id text, name text, public_visible boolean,
  views bigint, calls bigint, routes bigint, shares bigint,
  favorites bigint, reviews bigint, rating numeric)
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'apenas_administrador' using errcode = '42501';
  end if;
  return query select * from public.card_stats_rows(p_days);
end $$;
revoke all on function public.admin_card_stats(integer) from public, anon;
grant execute on function public.admin_card_stats(integer) to authenticated;

-- Empresa: só as próprias (vínculo owner_id definido pela administração
-- após contrato). Sem vínculo, retorna vazio — nunca dado de outra empresa.
create or replace function public.my_business_stats(p_days integer default 30)
returns table (
  target_kind text, target_id text, name text, public_visible boolean,
  views bigint, calls bigint, routes bigint, shares bigint,
  favorites bigint, reviews bigint, rating numeric)
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login_obrigatorio'; end if;
  return query select r.* from public.card_stats_rows(p_days) r
    join public.businesses b on b.id::text = r.target_id
    where r.target_kind = 'business' and b.owner_id = auth.uid();
end $$;
revoke all on function public.my_business_stats(integer) from public, anon;
grant execute on function public.my_business_stats(integer) to authenticated;

commit;

select 'card_stats_daily' as tabela,
  (select count(*) from public.card_stats_daily) as linhas,
  has_table_privilege('anon','public.card_stats_daily','select') as anon_le,
  has_function_privilege('anon','public.record_card_stat(text,text,text)','execute') as anon_registra,
  has_function_privilege('anon','public.admin_card_stats(integer)','execute') as anon_admin,
  has_function_privilege('authenticated','public.my_business_stats(integer)','execute') as conta_empresa;
