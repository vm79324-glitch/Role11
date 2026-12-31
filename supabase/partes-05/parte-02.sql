      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_auth', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to authenticated using (public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_auth', v_tbl);
    end if;
  end loop;
end $$;

-- 5. Gatilhos de proteção da faixa ------------------------------------------
create or replace function public.protect_age_band()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Empresa só com 18+.
  if new.account_type = 'empresa' and coalesce(new.age_band, '') <> '18+' then
    raise exception 'Conta de empresa exige faixa etária 18+.'
      using errcode = 'check_violation';
  end if;
  if tg_op = 'INSERT' then
    if new.age_band is not null and new.age_declared_at is null then
      new.age_declared_at := now();
    end if;
    return new;
  end if;
  -- Adolescente não se promove a 18+ sozinho; só o administrador corrige.
  if old.age_band = '14-17' and new.age_band = '18+'
     and not public.is_admin() then
    raise exception 'Troca de faixa etária de adolescente exige o administrador.'
      using errcode = 'check_violation';
  end if;
  if new.age_band is distinct from old.age_band then
    new.age_declared_at := now();
  end if;
  return new;
end $$;

do $$
begin
  if to_regclass('public.profiles') is not null then
    drop trigger if exists protect_age_band on public.profiles;
    create trigger protect_age_band
      before insert or update on public.profiles
      for each row execute function public.protect_age_band();
    -- Cliente pode declarar a própria faixa na criação do perfil e registrar
    -- a ciência do responsável; leitura continua só do próprio/admin (04).
    grant insert (age_band, guardian_ack_at) on public.profiles to authenticated;
    grant update (age_band, guardian_ack_at) on public.profiles to authenticated;
  end if;
end $$;

-- 6. Conferência final (só contagens, sem dado pessoal) ---------------------
select
  (select count(*) from public.profiles where age_band = '14-17') as perfis_14_17,
  (select count(*) from public.profiles where age_band = '18+') as perfis_18_mais,
  (select count(*) from public.profiles where age_band is null) as perfis_sem_faixa,
  (select count(*) from pg_policies
    where schemaname = 'public' and policyname like '%\_age\_gate\_%') as politicas_idade;

commit;

notify pgrst, 'reload schema';
