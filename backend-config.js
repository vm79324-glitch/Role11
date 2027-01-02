"use strict";

/* Configuração pública do backend (Supabase).
   Projeto Free criado em São Paulo em 2026-12-31, com Data API e RLS
   automático ativados. Aqui entram SOMENTE a URL do projeto e a chave
   publishable (pública, limitada pelas regras do servidor).
   Nunca colocar aqui service role/secret key, senha do banco ou segredo
   do Google: isso nunca vai para o aparelho nem para o código público. */
window.BORA_BACKEND = {
  supabaseUrl: "https://obzwcqaqhpinawgcojpb.supabase.co",
  supabaseAnonKey: "sb_publishable_Stio1YdelfmC1UPsYvz5zg_6671uYjz",
  /* Chave pública VAPID (Web Push). A privada fica só no servidor. */
  vapidPublicKey: "BNihxg6giUZroPeYFURoYddTTRLmWzrQW-Xn71mPlAu1GULYlnJWTOmXVoF7ZC60YLrGMtCpAvE4JbF70eXSHdE"
};
