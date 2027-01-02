-- 24: candidatos a evento de fontes oficiais/públicas.
-- Coleta automática NUNCA publica: entra pendente e só o administrador aprova.
create table if not exists public.event_sources (
  id text primary key, name text not null, url text not null,
  kind text not null default 'oficial', active boolean not null default true,
  notes text not null default '', created_at timestamptz not null default now()
);
create table if not exists public.event_candidates (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 4 and 160),
  summary text not null default '' check (char_length(summary) <= 280),
  starts_at timestamptz, ends_at timestamptz,
  location_text text not null default '',
  category text not null default 'cultura',
  age_rating smallint not null default 0 check (age_rating in (0,14,16,18)),
  has_alcohol boolean not null default false,
  source_name text not null, source_url text not null,
  dedupe_key text not null unique,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  event_id text, collected_at timestamptz not null default now(), reviewed_at timestamptz
);
alter table public.event_sources enable row level security;
alter table public.event_candidates enable row level security;
revoke all on public.event_sources, public.event_candidates from anon, authenticated;

insert into public.event_sources(id,name,url,kind,notes) values
('prefeitura-agenda-cultural','Prefeitura — Agenda Cultural','https://www.uruguaiana.rs.gov.br/portal/noticias/3/1/9/0/0/0','oficial','Notícias oficiais; coleta diária de títulos/links.'),
('prefeitura-agenda','Prefeitura — Agenda','https://www.uruguaiana.rs.gov.br/portal/agenda','oficial','Agenda oficial; pode estar vazia.'),
('turismo-agenda','Turismo Uruguaiana — Agenda','https://turismo.uruguaiana.rs.gov.br/','oficial','Conferência manual assistida; sem foto/texto copiado.'),
('sesc-uruguaiana','Sesc Uruguaiana','https://www.sesc-rs.com.br/uruguaiana/','publica','Agenda e notícias da unidade.'),
('camara-uruguaiana','Câmara Municipal','https://www.uruguaiana.rs.leg.br/comunicacoes/noticias/','oficial','Eventos abertos à comunidade; conferência manual.'),
('unipampa-uruguaiana','Unipampa Campus Uruguaiana','https://unipampa.edu.br/uruguaiana/noticias','oficial','Notícias do campus; só evento público local.')
on conflict(id) do update set name=excluded.name,url=excluded.url,kind=excluded.kind,notes=excluded.notes;

create or replace function public.coletar_candidatos_eventos(p_itens jsonb)
returns integer language plpgsql security definer set search_path=public as $$
declare v_item jsonb; v_n int:=0; v_age smallint; v_alcool boolean;
begin
  if jsonb_typeof(p_itens)<>'array' then raise exception 'lista_invalida'; end if;
  for v_item in select * from jsonb_array_elements(p_itens) loop
    v_alcool:=coalesce((v_item->>'has_alcohol')::boolean,false);
    v_age:=case when v_alcool then 18 else coalesce((v_item->>'age_rating')::smallint,0) end;
    if v_age not in (0,14,16,18) then v_age:=14; end if;
    insert into public.event_candidates(title,summary,starts_at,ends_at,location_text,category,age_rating,has_alcohol,source_name,source_url,dedupe_key)
    values(left(trim(v_item->>'title'),160),left(coalesce(v_item->>'summary',''),280),
      nullif(v_item->>'starts_at','')::timestamptz,nullif(v_item->>'ends_at','')::timestamptz,
      left(coalesce(v_item->>'location_text',''),160),coalesce(nullif(v_item->>'category',''),'cultura'),
      v_age,v_alcool,left(v_item->>'source_name',120),left(v_item->>'source_url',500),left(v_item->>'dedupe_key',300))
    on conflict(dedupe_key) do nothing;
    if found then v_n:=v_n+1; end if;
  end loop;
  return v_n;
end $$;
revoke all on function public.coletar_candidatos_eventos(jsonb) from public,anon,authenticated;
grant execute on function public.coletar_candidatos_eventos(jsonb) to service_role;

create or replace function public.admin_pending_event_candidates()
returns setof public.event_candidates language plpgsql security definer set search_path=public as $$
begin
  if not public.is_admin() then raise exception 'apenas_administrador' using errcode='42501'; end if;
  return query select * from public.event_candidates where status='pending'
    order by starts_at nulls last, collected_at desc limit 50;
end $$;
revoke all on function public.admin_pending_event_candidates() from public,anon;
grant execute on function public.admin_pending_event_candidates() to authenticated;

create or replace function public.admin_review_event_candidate(p_id uuid,p_status text)
returns text language plpgsql security definer set search_path=public as $$
declare c public.event_candidates; v_event text;
begin
  if not public.is_admin() then raise exception 'apenas_administrador' using errcode='42501'; end if;
  if p_status not in ('approved','rejected') then raise exception 'status_invalido'; end if;
  select * into c from public.event_candidates where id=p_id and status='pending' for update;
  if not found then raise exception 'candidato_nao_pendente'; end if;
  if p_status='approved' then
    if c.starts_at is null or c.starts_at < now()-interval '1 day' then
      raise exception 'data_futura_obrigatoria'; end if;
    v_event:='fonte-'||c.id::text;
    insert into public.events(id,title,description,category,status,source,starts_at,ends_at,period,location_text,age_rating,has_alcohol,data)
    values(v_event,c.title,
      case when c.summary<>'' then c.summary else 'Evento divulgado por fonte oficial. Confira os detalhes na fonte.' end,
      c.category,'published','fonte_oficial_aprovada',c.starts_at,c.ends_at,
      case when extract(hour from c.starts_at at time zone 'America/Sao_Paulo')<12 then 'dia'
           when extract(hour from c.starts_at at time zone 'America/Sao_Paulo')<19 then 'noite' else 'madrugada' end,
      c.location_text,c.age_rating,c.has_alcohol,
      jsonb_build_object('source_name',c.source_name,'source_url',c.source_url,'candidate_id',c.id))
    on conflict(id) do nothing;
  end if;
  update public.event_candidates set status=p_status,event_id=v_event,reviewed_at=now() where id=p_id;
  return p_status;
end $$;
revoke all on function public.admin_review_event_candidate(uuid,text) from public,anon;
grant execute on function public.admin_review_event_candidate(uuid,text) to authenticated;

select (select count(*) from public.event_sources where active) as fontes_ativas,
       (select count(*) from public.event_candidates where status='pending') as candidatos_pendentes;

-- Coleta diária gratuita (10h UTC = 7h em Uruguaiana), só pendentes.
do $$
begin
  if exists (select 1 from pg_extension where extname='pg_cron')
     and exists (select 1 from pg_extension where extname='pg_net')
     and not exists (select 1 from cron.job where jobname='conecta-coletar-eventos') then
    perform cron.schedule('conecta-coletar-eventos','0 10 * * *',$cron$
      select net.http_post(
        url := 'https://obzwcqaqhpinawgcojpb.supabase.co/functions/v1/coletar-eventos',
        headers := jsonb_build_object('Content-Type','application/json'),
        body := '{}'::jsonb);
    $cron$);
  end if;
end $$;
select jobname,schedule,active from cron.job where jobname='conecta-coletar-eventos';
