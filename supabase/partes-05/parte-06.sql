revoke execute on function public.my_age_band() from public;
revoke execute on function public.can_see_age_rating(smallint) from public;
revoke execute on function public.can_participate() from public;
grant execute on function public.my_age_band() to anon, authenticated;
grant execute on function public.can_see_age_rating(smallint)
  to anon, authenticated;
grant execute on function public.can_participate() to authenticated;

-- 6. Políticas restritivas por idade ---------------------------------------
-- RESTRICTIVE: somam-se (AND) às políticas permissivas do 04, sem
-- recriá-las. Leitura por faixa; escrita só até a própria faixa e só
-- participando (administrador passa por can_see/can_participate).
do $$
declare
  v_tbl text;
begin
  foreach v_tbl in array array['events', 'businesses', 'places'] loop
    if to_regclass('public.' || v_tbl) is not null then
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_anon', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to anon using (age_rating <= 14)',
        v_tbl || '_age_gate_anon', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_auth', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for select '
        'to authenticated using (public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_auth', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_insert', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for insert '
        'to authenticated with check (public.can_participate() '
        'and public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_insert', v_tbl);
      execute format('drop policy if exists %I on public.%I',
                     v_tbl || '_age_gate_update', v_tbl);
      execute format(
        'create policy %I on public.%I as restrictive for update '
        'to authenticated using (public.can_see_age_rating(age_rating)) '
        'with check (public.can_participate() '
        'and public.can_see_age_rating(age_rating))',
        v_tbl || '_age_gate_update', v_tbl);
    end if;
  end loop;
end $$;

-- 7. Gatilhos de proteção ---------------------------------------------------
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

-- Espelho account_blocked <-> status/is_active. Nome zz_ de propósito:
-- gatilhos BEFORE disparam em ordem alfabética, então este roda DEPOIS
-- de protect_age_band/protect_profile (04) e espelha o estado final —
-- inclusive bloqueio/desbloqueio pelas funções admin_* do 03, que só
-- mexem em status.
create or replace function public.sync_account_blocked()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE'
     and new.account_blocked is distinct from old.account_blocked
     and new.status is not distinct from old.status
     and new.is_active is not distinct from old.is_active then
    -- Mudou só o espelho (código legado): ele manda no status.
    new.status := case when new.account_blocked then 'blocked' else 'active' end;
    new.is_active := not new.account_blocked;
  else
    new.account_blocked :=
      (new.status = 'blocked' or not coalesce(new.is_active, true));
  end if;
  return new;
end $$;

do $$
begin
  drop trigger if exists protect_age_band on public.profiles;
  create trigger protect_age_band
    before insert or update on public.profiles
    for each row execute function public.protect_age_band();
  drop trigger if exists zz_sync_account_blocked on public.profiles;
  create trigger zz_sync_account_blocked
    before insert or update on public.profiles
    for each row execute function public.sync_account_blocked();
  -- Cliente declara a própria faixa e a ciência do responsável;
  -- age_declared_at/account_blocked/status nunca pelo cliente.
  grant insert (age_band, guardian_ack_at) on public.profiles to authenticated;
  grant update (age_band, guardian_ack_at) on public.profiles to authenticated;
end $$;

