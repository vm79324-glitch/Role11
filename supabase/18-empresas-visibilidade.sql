-- 18-empresas-visibilidade.sql — Estabelecimento só aparece ao público
-- depois do contrato fechado (decisão do Vinicius em 02/01/2027).
-- public_visible nasce DESLIGADO: as 13 empresas atuais ficam visíveis
-- só para o administrador (e para a própria empresa dona, se houver).
-- Quando fechar negócio, o administrador ativa aquela empresa na página
-- ADM (função admin_set_business_visibility). Idempotente: rodar de novo
-- não desliga empresa já ativada. Nada é apagado.
begin;

alter table public.businesses
  add column if not exists public_visible boolean not null default false;

-- Leitura: público só vê empresa aprovada E ativada; dono vê a própria;
-- administrador vê todas. A trava de idade (políticas restritivas
-- businesses_age_gate_*) continua valendo por cima desta.
drop policy if exists businesses_select_public on public.businesses;
create policy businesses_select_public on public.businesses
  for select to anon, authenticated
  using (
    (status = 'approved' and public_visible)
    or submitted_by = auth.uid()
    or owner_id = auth.uid()
    or public.is_admin()
  );

-- Empresa comum não se ativa sozinha: mudança de public_visible por
-- quem não é administrador volta ao valor anterior.
create or replace function public.protect_business_visibility()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.public_visible := old.public_visible;
  end if;
  return new;
end;
$$;
drop trigger if exists protect_business_visibility on public.businesses;
create trigger protect_business_visibility
  before update on public.businesses
  for each row execute function public.protect_business_visibility();

-- Ativar/desativar na página do administrador. Só administrador;
-- a função recusa qualquer outra conta.
create or replace function public.admin_set_business_visibility(
  p_business uuid, p_visible boolean)
returns boolean
language plpgsql security definer set search_path = public
as $$
declare
  v_visible boolean;
begin
  if not public.is_admin() then
    raise exception 'sem permissão';
  end if;
  update public.businesses
     set public_visible = coalesce(p_visible, false)
   where id = p_business
   returning public_visible into v_visible;
  if not found then
    raise exception 'empresa não encontrada';
  end if;
  return v_visible;
end;
$$;
revoke all on function public.admin_set_business_visibility(uuid, boolean) from public, anon;
grant execute on function public.admin_set_business_visibility(uuid, boolean) to authenticated;

select
  exists(select 1 from information_schema.columns
          where table_schema = 'public' and table_name = 'businesses'
            and column_name = 'public_visible') as coluna_existe,
  (select count(*) from public.businesses) as empresas_total,
  (select count(*) from public.businesses where public_visible) as empresas_visiveis_publico,
  (select count(*) from public.businesses where not public_visible) as empresas_ocultas,
  exists(select 1 from pg_policies
          where schemaname = 'public' and tablename = 'businesses'
            and policyname = 'businesses_select_public'
            and qual like '%public_visible%') as politica_com_visibilidade,
  has_function_privilege('anon',
    'public.admin_set_business_visibility(uuid, boolean)', 'execute') as anon_executa,
  has_function_privilege('authenticated',
    'public.admin_set_business_visibility(uuid, boolean)', 'execute') as auth_executa;

commit;
