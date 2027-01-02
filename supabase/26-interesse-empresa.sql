-- 26: interesse de empresa ("Quero participar"), sem cobrança.
-- Entra pendente só para o administrador. Não publica empresa, não cobra,
-- não envia mensagem. Exige login, conta ativa e faixa 18+ declarada.
-- LGPD mínimo: só dados de contato comercial autorizados; apagar a conta
-- apaga o interesse (cascade do perfil); baixar dados inclui a tabela.

begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table if not exists public.business_leads (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  business_name text not null check (char_length(btrim(business_name)) between 2 and 80),
  responsible_name text not null check (char_length(btrim(responsible_name)) between 2 and 80),
  category text not null check (category in
    ('alimentacao','comercio','servicos','beleza_saude','bar_noite','cultura_lazer','turismo','outro')),
  neighborhood text not null default '' check (char_length(neighborhood) <= 80),
  contact_phone text not null default '' check (char_length(contact_phone) <= 30),
  contact_email text not null default '' check (char_length(contact_email) <= 120),
  plan_interest text not null default 'ainda_nao_sei' check (plan_interest in
    ('presenca','essencial','plus','destaque','ainda_nao_sei')),
  contact_authorized boolean not null check (contact_authorized),
  adult_declared boolean not null check (adult_declared),
  status text not null default 'pending' check (status in ('pending','contacted','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  check (btrim(contact_phone) <> '' or btrim(contact_email) <> ''),
  check (contact_email = '' or contact_email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')
);
create index if not exists business_leads_user_idx
  on public.business_leads(user_id, created_at desc);
create index if not exists business_leads_status_idx
  on public.business_leads(status, created_at desc);
alter table public.business_leads enable row level security;
revoke all on public.business_leads from anon, authenticated;

create or replace function public.submit_business_lead(
  p_business_name text, p_responsible_name text, p_category text,
  p_neighborhood text, p_contact_phone text, p_contact_email text,
  p_plan_interest text, p_contact_authorized boolean, p_adult_declared boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_age text; v_status text; v_blocked boolean;
begin
  if v_uid is null then raise exception 'login_obrigatorio'; end if;
  select age_band, status, coalesce(account_blocked,false)
    into v_age, v_status, v_blocked from public.profiles where id = v_uid;
  if not found then raise exception 'perfil_nao_encontrado'; end if;
  if v_status = 'blocked' or v_blocked then raise exception 'conta_bloqueada'; end if;
  if v_age is distinct from '18+' or not coalesce(p_adult_declared,false) then
    raise exception 'somente_18'; end if;
  if not coalesce(p_contact_authorized,false) then
    raise exception 'autorizacao_contato_obrigatoria'; end if;
  -- Anti-spam: 3 por hora, 5 por dia, sem repetir empresa pendente igual.
  if (select count(*) from public.business_leads
       where user_id = v_uid and created_at > now() - interval '1 hour') >= 3
     or (select count(*) from public.business_leads
       where user_id = v_uid and created_at > now() - interval '1 day') >= 5 then
    raise exception 'limite_interesse_empresa'; end if;
  if exists (select 1 from public.business_leads
      where user_id = v_uid and status = 'pending'
        and lower(btrim(business_name)) = lower(btrim(coalesce(p_business_name,'')))) then
    raise exception 'interesse_ja_pendente'; end if;
  insert into public.business_leads(user_id,business_name,responsible_name,category,
    neighborhood,contact_phone,contact_email,plan_interest,contact_authorized,adult_declared)
  values(v_uid,btrim(p_business_name),btrim(p_responsible_name),p_category,
    left(btrim(coalesce(p_neighborhood,'')),80),
    left(btrim(coalesce(p_contact_phone,'')),30),
    lower(left(btrim(coalesce(p_contact_email,'')),120)),
    coalesce(nullif(p_plan_interest,''),'ainda_nao_sei'),true,true)
  returning id into v_id;
  return v_id;
end $$;
revoke all on function public.submit_business_lead(text,text,text,text,text,text,text,boolean,boolean)
  from public, anon;
grant execute on function public.submit_business_lead(text,text,text,text,text,text,text,boolean,boolean)
  to authenticated;

create or replace function public.my_business_leads()
returns setof public.business_leads language plpgsql security definer
set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login_obrigatorio'; end if;
  return query select * from public.business_leads
    where user_id = auth.uid() order by created_at desc limit 20;
end $$;
revoke all on function public.my_business_leads() from public, anon;
grant execute on function public.my_business_leads() to authenticated;

create or replace function public.delete_my_business_lead(p_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login_obrigatorio'; end if;
  delete from public.business_leads where id = p_id and user_id = auth.uid();
  return found;
end $$;
revoke all on function public.delete_my_business_lead(uuid) from public, anon;
grant execute on function public.delete_my_business_lead(uuid) to authenticated;

create or replace function public.admin_pending_business_leads()
returns setof public.business_leads language plpgsql security definer
set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'apenas_administrador' using errcode='42501'; end if;
  return query select * from public.business_leads
    where status = 'pending' order by created_at asc limit 100;
end $$;
revoke all on function public.admin_pending_business_leads() from public, anon;
grant execute on function public.admin_pending_business_leads() to authenticated;

-- Admin: contacted = contato feito (não publica), rejected = recusar/spam,
-- deleted = excluir o dado de contato de vez.
create or replace function public.admin_review_business_lead(p_id uuid, p_status text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'apenas_administrador' using errcode='42501'; end if;
  if p_status not in ('contacted','rejected','deleted') then
    raise exception 'status_invalido'; end if;
  if p_status = 'deleted' then
    delete from public.business_leads where id = p_id;
    if not found then raise exception 'interesse_nao_encontrado'; end if;
    return 'deleted';
  end if;
  update public.business_leads set status = p_status, reviewed_at = now()
   where id = p_id and status = 'pending';
  if not found then raise exception 'interesse_nao_pendente'; end if;
  return p_status;
end $$;
revoke all on function public.admin_review_business_lead(uuid,text) from public, anon;
grant execute on function public.admin_review_business_lead(uuid,text) to authenticated;

-- Baixar meus dados: inclui business_leads na lista da exportação existente.
do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.export_my_data()'::regprocedure);
  if position('business_leads' in v_def) = 0 then
    v_def := replace(v_def, '(''businesses'',',
      '(''business_leads'', array[''user_id'']), (''businesses'',');
    if position('business_leads' in v_def) = 0 then
      raise exception 'export_my_data_sem_ponto_de_insercao';
    end if;
    execute v_def;
  end if;
end $$;

select (select count(*) from public.business_leads where status='pending') as interesses_pendentes,
  has_table_privilege('anon','public.business_leads','select') as anon_le,
  has_table_privilege('authenticated','public.business_leads','select') as autenticado_le_direto,
  has_function_privilege('anon','public.submit_business_lead(text,text,text,text,text,text,text,boolean,boolean)','execute') as anon_envia;

commit;
notify pgrst, 'reload schema';
