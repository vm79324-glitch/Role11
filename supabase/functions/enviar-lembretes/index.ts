// Envia lembretes Web Push gratuitos dos encontros marcados ("vou").
// Roda no plano Free do Supabase (Edge Functions + pg_cron/pg_net).
// Chave privada VAPID: lida do Vault via RPC só-service_role.
// Nunca coloque a chave privada neste arquivo.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const VAPID_PUBLIC =
  "BNihxg6giUZroPeYFURoYddTTRLmWzrQW-Xn71mPlAu1GULYlnJWTOmXVoF7ZC60YLrGMtCpAvE4JbF70eXSHdE";

Deno.serve(async (req) => {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
  const { data: segredoOk } = await supabase.rpc("cron_secret_ok", { p_secret: req.headers.get("x-cron-secret") ?? "" });
  if (!segredoOk) return Response.json({ erro: "não autorizado" }, { status: 401 });
  const { data: privada, error: erroChave } =
    await supabase.rpc("push_vapid_privada");
  if (erroChave || !privada) {
    return Response.json({ erro: "chave indisponível" }, { status: 500 });
  }
  webpush.setVapidDetails(
    "mailto:Vm79324@gmail.com",
    VAPID_PUBLIC,
    privada as string,
  );
  const { data: devidos, error } = await supabase.rpc("push_lembretes_devidos");
  if (error) return Response.json({ erro: error.message }, { status: 500 });

  let enviados = 0;
  for (const item of devidos ?? []) {
    const payload = JSON.stringify({
      titulo: "Conecta Uruguaiana",
      corpo: `Você marcou: ${item.titulo} — ${item.quando}.`,
      tag: `lembrete-${item.event_id}`,
      url: "./#roles",
    });
    try {
      await webpush.sendNotification(
        { endpoint: item.endpoint, keys: { p256dh: item.p256dh, auth: item.auth } },
        payload,
      );
      await supabase.rpc("push_registrar_envio", {
        p_user: item.user_id,
        p_event: item.event_id,
      });
      enviados++;
    } catch (e) {
      const status = (e as { statusCode?: number }).statusCode;
      if (status === 404 || status === 410) {
        await supabase.rpc("push_remover_assinatura", { p_endpoint: item.endpoint });
      }
    }
  }
  return Response.json({ enviados });
});
