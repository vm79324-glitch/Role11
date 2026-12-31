-- 2. Reparo da função legada current_user_age() ----------------------------
-- Se ela existir (qualquer sobrecarga em public), o corpo passa a ler
-- SÓ profiles.age_band. Tipo de retorno e argumentos são preservados
-- (CREATE OR REPLACE não muda assinatura); os grants existentes também
-- são preservados, para não quebrar política legada que a chame como
-- anon/authenticated. Sem faixa declarada, devolve null/false: nunca
-- inventa idade. Se não existir, nada é criado com esse nome.
do $$
declare
  v_fn record;
  v_uid text;
  v_expr text;
begin
  for v_fn in
    select p.oid,
           pg_get_function_identity_arguments(p.oid) as args,
           p.pronargs as nargs,
           format_type(p.prorettype, null) as rettype
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = 'current_user_age'
  loop
    if v_fn.nargs = 0 then
      v_uid := 'auth.uid()';
    elsif v_fn.nargs = 1 then
      v_uid := '(select p2.id from public.profiles p2 where p2.id::text = $1::text)';
    else
      raise notice 'current_user_age(%) com % argumentos: nao reparada, auditar a mao.',
        v_fn.args, v_fn.nargs;
      continue;
    end if;
    if v_fn.rettype in ('smallint', 'integer', 'bigint', 'numeric',
                         'real', 'double precision') then
      v_expr := 'case p.age_band when ''18+'' then 18 '
             || 'when ''14-17'' then 14 else null end';
    elsif v_fn.rettype in ('text', 'character varying', 'character') then
      v_expr := 'p.age_band';
    elsif v_fn.rettype = 'boolean' then
      v_expr := 'coalesce(p.age_band = ''18+'', false)';
    else
      raise notice 'current_user_age(%) retorna %: nao reparada, auditar a mao.',
        v_fn.args, v_fn.rettype;
      continue;
    end if;
    execute format(
      'create or replace function public.current_user_age(%s) '
      || 'returns %s language sql stable security definer '
      || 'set search_path = public as $fn$ '
      || 'select %s from public.profiles p where p.id = %s '
      || '$fn$',
      v_fn.args, v_fn.rettype, v_expr, v_uid);
    raise notice 'current_user_age(%) reparada: agora le so age_band.', v_fn.args;
  end loop;
end $$;

-- 3. Normalização dos dados existentes (antes das travas) ------------------
-- Valores fora do vocabulário viram o padrão mais protetivo; conteúdo
-- com bebida/madrugada/bar vira 18+. Nenhuma linha é apagada.
do $$
begin
  update public.profiles set age_band = null
   where age_band is not null and age_band not in ('14-17', '18+');
  -- Bloqueio legado (account_blocked) manda no status; e vice-versa.
  update public.profiles
     set status = 'blocked', is_active = false
   where account_blocked and status <> 'blocked';
  update public.profiles
     set account_blocked = (status = 'blocked' or not coalesce(is_active, true))
   where account_blocked is distinct from
         (status = 'blocked' or not coalesce(is_active, true));
  alter table public.profiles
    alter column account_blocked set default false,
    alter column account_blocked set not null;

  if to_regclass('public.events') is not null then
    update public.events set has_alcohol = false where has_alcohol is null;
    update public.events set age_rating = 14
     where age_rating is null or age_rating not in (0, 14, 16, 18);
    update public.events set age_rating = 18 where has_alcohol;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'events'
                  and column_name = 'period') then
      update public.events set age_rating = 18 where period = 'madrugada';
    end if;
    alter table public.events
      alter column age_rating set default 14,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
  if to_regclass('public.businesses') is not null then
    update public.businesses set has_alcohol = false where has_alcohol is null;
    update public.businesses set age_rating = 14
     where age_rating is null or age_rating not in (0, 14, 16, 18);
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'businesses'
                  and column_name = 'category') then
      update public.businesses
         set has_alcohol = true, age_rating = 18
       where category = 'bar_noite';
    end if;
    update public.businesses set age_rating = 18 where has_alcohol;
    alter table public.businesses
      alter column age_rating set default 0,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
  if to_regclass('public.places') is not null then
    update public.places set has_alcohol = false where has_alcohol is null;
    update public.places set age_rating = 14
     where age_rating is null or age_rating not in (0, 14, 16, 18);
    update public.places set age_rating = 18 where has_alcohol;
    alter table public.places
      alter column age_rating set default 0,
      alter column age_rating set not null,
      alter column has_alcohol set default false,
      alter column has_alcohol set not null;
  end if;
end $$;

