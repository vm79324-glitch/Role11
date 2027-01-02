-- 29-idade-reforco.sql — Conecta Uruguaiana
-- Registro mínimo do método de aferição de idade (ECA Digital / guia ANPD).
-- Sem documento, sem foto, sem data de nascimento: só faixa, data e método.
-- Idempotente. Não apaga dado algum.
begin;

alter table public.profiles
  add column if not exists age_method text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_age_method_check'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_age_method_check
      check (age_method is null
             or age_method in ('autodeclaracao', 'loja', 'verificacao'));
  end if;
end $$;

comment on column public.profiles.age_method is
  'Método da faixa etária: autodeclaracao, loja (sinal da Play/App Store) ou verificacao. Sem documento nem foto guardados.';

create or replace function public.protect_age_band()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_privilegiado boolean :=
    public.is_admin()
    or current_user in ('postgres', 'service_role', 'supabase_admin');
begin
  -- Empresa só com 18+.
  if new.account_type = 'empresa' and coalesce(new.age_band, '') <> '18+' then
    raise exception 'Conta de empresa exige faixa etária 18+.'
      using errcode = 'check_violation';
  end if;

  if tg_op = 'INSERT' then
    if new.age_band is not null then
      if new.age_declared_at is null then
        new.age_declared_at := now();
      end if;
      if not v_privilegiado then
        -- Usuário comum só registra autodeclaração.
        new.age_method := 'autodeclaracao';
      end if;
    end if;
    return new;
  end if;

  -- Adolescente não se promove a 18+ sozinho; só o administrador corrige.
  if old.age_band = '14-17' and new.age_band = '18+'
     and not v_privilegiado then
    raise exception 'Troca de faixa etária de adolescente exige o administrador.'
      using errcode = 'check_violation';
  end if;

  -- Usuário comum não forja método forte (loja/verificação).
  if not v_privilegiado
     and new.age_method is distinct from old.age_method
     and coalesce(new.age_method, '') <> 'autodeclaracao' then
    raise exception 'Método de aferição de idade não pode ser alterado pelo usuário.'
      using errcode = 'check_violation';
  end if;

  -- Ciência do responsável, uma vez registrada, não some pelo aparelho.
  if old.guardian_ack_at is not null and new.guardian_ack_at is null
     and not v_privilegiado then
    new.guardian_ack_at := old.guardian_ack_at;
  end if;

  if new.age_band is distinct from old.age_band then
    new.age_declared_at := now();
    if not v_privilegiado then
      new.age_method := 'autodeclaracao';
    end if;
  end if;
  return new;
end $function$;

-- Verificação: coluna existe, gatilho presente, nenhum método inválido.
select
  (select count(*) from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'age_method') as coluna_age_method,
  (select count(*) from pg_trigger
    where tgrelid = 'public.profiles'::regclass
      and tgname = 'protect_age_band' and not tgisinternal) as gatilho,
  (select count(*) from public.profiles
    where age_method is not null
      and age_method not in ('autodeclaracao', 'loja', 'verificacao')) as invalidos,
  (select count(*) from public.profiles) as perfis;

commit;
