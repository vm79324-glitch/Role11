        or public.is_admin()
      );
  else
    execute format(
      'create policy events_read on public.events '
      || 'for select to anon, authenticated '
      || 'using (status = ''published'' or %s or public.is_admin())', v_org_cond);
  end if;
  execute format(
    'create policy events_insert on public.events '
    || 'for insert to authenticated '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status in (''draft'', ''pending_payment'')))', v_org_cond);
  execute format(
    'create policy events_update on public.events '
    || 'for update to authenticated '
    || 'using (%s or public.is_admin()) '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status <> ''published''))', v_org_cond, v_org_cond);
  execute format(
    'create policy events_delete on public.events '
    || 'for delete to authenticated '
    || 'using (%s or public.is_admin())', v_org_cond);

  -- places: curadoria do administrador; público só publicado/aprovado.
  if to_regclass('public.places') is not null then
    grant select on public.places to anon, authenticated;
    grant insert, update, delete on public.places to authenticated;
    create policy places_read on public.places
      for select to anon, authenticated
      using (status::text in ('published', 'approved') or public.is_admin());
    create policy places_write_admin on public.places
      for insert to authenticated
      with check (public.is_admin());
    create policy places_update_admin on public.places
      for update to authenticated
      using (public.is_admin()) with check (public.is_admin());
    create policy places_delete_admin on public.places
      for delete to authenticated
      using (public.is_admin());
  end if;

  -- reports: anon nada; usuário ativo denuncia e vê as próprias; admin
  -- lê todas e resolve pelas funções admin_* (sem update/delete direto).
  grant select, insert on public.reports to authenticated;
  execute format(
    'create policy reports_insert on public.reports '
    || 'for insert to authenticated '
    || 'with check (public.is_admin() or (%s and public.is_active_user() '
    || 'and status = ''open''))', v_rep_cond);
  execute format(
    'create policy reports_read on public.reports '
    || 'for select to authenticated '
    || 'using (%s or public.is_admin())', v_rep_cond);

  -- admin_users: nenhuma política e nenhum grant = cliente sem acesso.
  raise notice 'nucleo endurecido: businesses.dono=%, events.organizador=%, reports.denunciante=%',
    coalesce(v_owner, '(nenhum)'), coalesce(v_organizer, '(nenhum)'),
    coalesce(v_reporter, '(nenhum)');
end $$;

-- Tabelas opcionais de esquemas anteriores, se existirem neste banco:
-- conservador (dono/admin; business_hours público só de empresa aprovada).
do $$
declare
  v_tbl text;
  v_owner text;
  v_cond text;
begin
  foreach v_tbl in array array['interests','moderation_actions','payments',
                               'subscriptions'] loop
    if to_regclass('public.' || v_tbl) is null then
      continue;
    end if;
    select column_name into v_owner from information_schema.columns
     where table_schema = 'public' and table_name = v_tbl
       and column_name in ('user_id','owner_id','created_by','profile_id')
     order by case column_name when 'user_id' then 1 when 'owner_id' then 2
                               when 'created_by' then 3 else 4 end
     limit 1;
    v_cond := case when v_owner is not null and v_tbl <> 'moderation_actions'
                   then format('%I::text = auth.uid()::text', v_owner)
                   else 'false' end;
    execute format('grant select, insert, update, delete on public.%I to authenticated', v_tbl);
    execute format('create policy %I on public.%I for select to authenticated '
                   || 'using (%s or public.is_admin())',
                   v_tbl || '_read_hardened', v_tbl, v_cond);
    execute format('create policy %I on public.%I for insert to authenticated '
                   || 'with check (public.is_admin() or (%s and public.is_active_user()))',
                   v_tbl || '_insert_hardened', v_tbl, v_cond);
    execute format('create policy %I on public.%I for update to authenticated '
                   || 'using (%s or public.is_admin()) '
                   || 'with check (public.is_admin() or %s)',
                   v_tbl || '_update_hardened', v_tbl, v_cond, v_cond);
    execute format('create policy %I on public.%I for delete to authenticated '
                   || 'using (%s or public.is_admin())',
                   v_tbl || '_delete_hardened', v_tbl, v_cond);
  end loop;

  if to_regclass('public.business_hours') is not null then
    grant select on public.business_hours to anon, authenticated;
    grant insert, update, delete on public.business_hours to authenticated;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public'
                  and table_name = 'business_hours'
                  and column_name = 'business_id') then
      create policy business_hours_read on public.business_hours
        for select to anon, authenticated
        using (public.is_admin() or exists (
          select 1 from public.businesses b
           where b.id::text = business_hours.business_id::text
             and b.status = 'approved'));
      create policy business_hours_write on public.business_hours
        for insert to authenticated
        with check (public.is_admin());
      create policy business_hours_update on public.business_hours
        for update to authenticated
        using (public.is_admin()) with check (public.is_admin());
      create policy business_hours_delete on public.business_hours
        for delete to authenticated
        using (public.is_admin());
    else
      create policy business_hours_admin on public.business_hours
        for all to authenticated
        using (public.is_admin()) with check (public.is_admin());
    end if;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 5. Demais tabelas reais: endurecimento defensivo, sem inventar coluna
-- ---------------------------------------------------------------------------
-- deals/promos: público só com status publicado/aprovado (se existir).
-- reviews: idem; sem status, privada do autor/admin. Autor não aprova a
-- própria avaliação. submissions/owner_claims: privadas dono/admin, dono
-- não se aprova; apagar claim é só admin. favorites/event_interests/
-- promo_likes: privadas do dono/admin (contagem pública pelas views).
