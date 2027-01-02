"use strict";
/* Tema claro/escuro: roda antes da folha de estilos para não piscar.
   Primeira vez: segue o aparelho. Depois: vale a escolha da pessoa,
   guardada só neste aparelho. */
(function () {
  var CHAVE = "conecta-uruguaiana-tema";
  var consulta = window.matchMedia
    ? window.matchMedia("(prefers-color-scheme: dark)") : null;

  function escolhaGuardada() {
    try {
      var valor = localStorage.getItem(CHAVE);
      return valor === "claro" || valor === "escuro" ? valor : null;
    } catch (e) { return null; }
  }
  function temaDoAparelho() {
    return consulta && consulta.matches ? "escuro" : "claro";
  }
  function aplicar(tema) {
    var escuro = tema === "escuro";
    document.documentElement.setAttribute("data-tema", escuro ? "escuro" : "claro");
    document.documentElement.style.colorScheme = escuro ? "dark" : "light";
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute("content", escuro ? "#0b1226" : "#f7f8fb");
    var barra = document.querySelector(
      'meta[name="apple-mobile-web-app-status-bar-style"]');
    if (barra) barra.setAttribute("content", escuro ? "black-translucent" : "default");
    var botao = document.getElementById("botao-tema");
    if (botao) {
      botao.textContent = escuro ? "☀ Claro" : "🌙 Escuro";
      botao.setAttribute("aria-pressed", escuro ? "true" : "false");
      botao.setAttribute("aria-label",
        escuro ? "Usar tema claro" : "Usar tema escuro");
      botao.title = escuro ? "Tema claro" : "Tema escuro";
    }
  }
  function temaAtual() {
    return document.documentElement.getAttribute("data-tema") === "escuro"
      ? "escuro" : "claro";
  }

  aplicar(escolhaGuardada() || temaDoAparelho());

  /* Sem escolha guardada, acompanha a mudança do aparelho ao vivo. */
  if (consulta) {
    var aoMudarAparelho = function () {
      if (!escolhaGuardada()) aplicar(temaDoAparelho());
    };
    if (consulta.addEventListener) consulta.addEventListener("change", aoMudarAparelho);
    else if (consulta.addListener) consulta.addListener(aoMudarAparelho);
  }

  document.addEventListener("DOMContentLoaded", function () {
    aplicar(temaAtual());
    var botao = document.getElementById("botao-tema");
    if (!botao) return;
    botao.addEventListener("click", function () {
      var novo = temaAtual() === "escuro" ? "claro" : "escuro";
      try { localStorage.setItem(CHAVE, novo); } catch (e) { /* sem armazenamento */ }
      aplicar(novo);
    });
  });

  /* “Apagar meus dados deste aparelho” remove a escolha e volta ao aparelho. */
  window.temaVoltarAoAparelho = function () {
    try { localStorage.removeItem(CHAVE); } catch (e) { /* sem armazenamento */ }
    aplicar(temaDoAparelho());
  };
})();
