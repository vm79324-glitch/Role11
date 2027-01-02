-- Bora, Uruguaiana! — 14: apagar minha conta (delete_my_account)
-- Aplicar DEPOIS do 05..13. Idempotente e transacional.
--
-- LGPD: botão "Apagar minha conta" chama esta função. Ela só apaga a
-- conta de quem está logado (auth.uid()), nunca a de outra pessoa.
--   * apaga: perfil, interesses, favoritos, curtidas, notificações,
--     avaliações, vínculos de empresa, pedidos de posse, empresas e
--     anúncios/eventos da pessoa e a conta de login (auth.users);
--   * anonimiza e preserva: denúncias e envios de moderação (sem
--     identificar quem enviou), para segurança e investigação;
--   * NUNCA apaga o administrador único: se for o único admin, a
--     função recusa com mensagem clara (o app ficaria sem dono).

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

create or replace function public.delete_my_account()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_admins int := 0;
  v_eh_admin boolean := false;
  v_apagados jsonb := '{}'::jsonb;
  v_n int;
begin
  if v_uid is null then
    raise exception 'apagar a conta exige login';
  end if;

  if to_regclass('public.admin_users') is not null then
    select count(*) into v_admins from public.admin_users;
    select exists (select 1 from public.admin_users where user_id = v_uid)
      into v_eh_admin;
  end if;

  if v_eh_admin and v_admins <= 1 then
    raise exception 'administrador_unico: esta é a única conta administradora do aplicativo e não pode ser apagada por aqui';
  end if;

  -- Denúncias e moderação: preserva anonimizado (segurança).
  if to_regclass('public.reports') is not null then
    update public.reports set reporter_id = null where reporter_id = v_uid;
    get diagnostics v_n = row_count;
    v_apagados := v_apagados || jsonb_build_object('denuncias_anonimizadas', v_n);
    update public.reports set reviewed_by = null where reviewed_by = v_uid;
  end if;
  if to_regclass('public.submissions') is not null then
    update public.submissions
       set user_id = null, contact = null,
           payload = payload - 'email' - 'telefone' - 'whatsapp' - 'contato' - 'nome'
     where user_id = v_uid;
    update public.submissions set reviewed_by = null where reviewed_by = v_uid;
  end if;
  if to_regclass('public.owner_claims') is not null then
    update public.owner_claims set reviewed_by = null where reviewed_by = v_uid;
    delete from public.owner_claims where user_id = v_uid;
  end if;

  -- Lugares editoriais criados pela pessoa: anonimiza a autoria.
  if to_regclass('public.places') is not null then
    update public.places set created_by = null where created_by = v_uid;
  end if;
  if to_regclass('public.app_settings') is not null then
    update public.app_settings set updated_by = null where updated_by = v_uid;
  end if;

  -- Conteúdo e dados pessoais da pessoa: apaga.
  if to_regclass('public.event_interests') is not null then
    delete from public.event_interests where user_id = v_uid;
    get diagnostics v_n = row_count;
    v_apagados := v_apagados || jsonb_build_object('interesses_roles', v_n);
  end if;
  if to_regclass('public.place_interests') is not null then
    delete from public.place_interests where user_id = v_uid;
  end if;
  if to_regclass('public.favorites') is not null then
    delete from public.favorites where user_id = v_uid;
  end if;
  if to_regclass('public.promo_likes') is not null then
    delete from public.promo_likes where user_id = v_uid;
  end if;
  if to_regclass('public.notifications') is not null then
    delete from public.notifications where user_id = v_uid;
  end if;
  if to_regclass('public.reviews') is not null then
    delete from public.reviews where user_id = v_uid;
  end if;
  if to_regclass('public.business_members') is not null then
    delete from public.business_members where user_id = v_uid;
  end if;
  if to_regclass('public.deals') is not null then
    delete from public.deals where created_by = v_uid;
  end if;
  if to_regclass('public.promos') is not null then
    delete from public.promos where created_by = v_uid;
  end if;
  if to_regclass('public.events') is not null then
    delete from public.events
     where organizer_id = v_uid or owner_id = v_uid
        or created_by = v_uid or submitted_by = v_uid;
    get diagnostics v_n = row_count;
    v_apagados := v_apagados || jsonb_build_object('roles_apagados', v_n);
  end if;
  if to_regclass('public.businesses') is not null then
    delete from public.businesses where owner_id = v_uid;
    get diagnostics v_n = row_count;
    v_apagados := v_apagados || jsonb_build_object('empresas_apagadas', v_n);
    update public.businesses set submitted_by = null where submitted_by = v_uid;
  end if;
  if v_eh_admin then
    delete from public.admin_users where user_id = v_uid;
  end if;
  if to_regclass('public.profiles') is not null then
    delete from public.profiles where id = v_uid;
  end if;

  -- Conta de login: apaga do Auth (sessões e identidades caem junto).
  begin
    delete from auth.users where id = v_uid;
  exception when others then
    raise exception 'nao_consegui_apagar_login: %', sqlerrm;
  end;

  return jsonb_build_object('apagado', true, 'detalhes', v_apagados);
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

select
  to_regprocedure('public.delete_my_account()') is not null as funcao_existe,
  has_function_privilege('anon', 'public.delete_my_account()', 'execute')
    as anon_executa,
  has_function_privilege('authenticated', 'public.delete_my_account()',
    'execute') as authenticated_executa;

commit;

notify pgrst, 'reload schema';
