"use strict";

/* Bora, Uruguaiana! — versão inicial instalável (PWA).
   Rolês, estabelecimentos e contagens de exemplo rotulados, estado local
   guardado neste aparelho (localStorage) e login com Google ligado mais
   abaixo. Sem senha própria e sem cobrança nesta etapa. */

const TIPOS = {
  esporte: "Esporte", jovens: "Jovens", rimas: "Rimas e música",
  cursos: "Estudo e trabalho", cultura: "Cultura", natureza: "Natureza",
  noite: "Comida e noite"
};
const PERIODOS = { dia: "Dia", noite: "Noite", madrugada: "Madrugada" };
/* Idade mínima 14 anos (decisão do dono). Classificação por conteúdo:
   0=Livre, 14, 16, 18. Faixa declarada: "14-17" ou "18+" (sem data de
   nascimento). Sem declaração, vale o padrão mais protetivo: só Livre/14+. */
const IDADES = { 0: "Livre", 14: "14+", 16: "16+", 18: "18+" };
function idadeSegura(valor) {
  const n = Number(valor);
  return [0, 14, 16, 18].includes(n) ? n : 14;
}
function seloIdade(idade) {
  const n = idadeSegura(idade);
  return `<span class="etiqueta idade-${n}" aria-label="Classificação etária: ${IDADES[n]}">${IDADES[n]}</span>`;
}

/* Rolês de EXEMPLO (contagens também são exemplos). */
const ROLES_EXEMPLO = [
  { id: "bike", titulo: "Passeio de bicicleta", tipo: "esporte", periodo: "dia",
    local: "Saída da Praça Barão do Rio Branco (exemplo)", horario: "domingo, 8h", idade: 0,
    vao: 18, interesse: 26 },
  { id: "jovens", titulo: "Encontro de jovens", tipo: "jovens", periodo: "noite",
    local: "Parcão (exemplo)", horario: "sexta, 19h", idade: 14, vao: 32, interesse: 41 },
  { id: "rimas", titulo: "Encontro de rimas", tipo: "rimas", periodo: "noite",
    local: "Praça Barão do Rio Branco (exemplo)", horario: "sábado, 20h", idade: 14,
    vao: 23, interesse: 35 },
  { id: "curso", titulo: "Curso de qualificação", tipo: "cursos", periodo: "dia",
    local: "Centro (exemplo)", horario: "segunda a sexta, 14h", idade: 14, vao: 12, interesse: 30 },
  { id: "teatro", titulo: "Palestra no Teatro Rosalina", tipo: "cultura", periodo: "noite",
    local: "Teatro Municipal Rosalina Pandolfo Lisboa (exemplo)", horario: "quinta, 19h30", idade: 0,
    vao: 45, interesse: 58 },
  { id: "caminhada", titulo: "Caminhada no Parcão", tipo: "natureza", periodo: "dia",
    local: "Parcão (exemplo)", horario: "sábado, 7h30", idade: 0, vao: 9, interesse: 14 },
  { id: "violao", titulo: "Roda de violão e mate", tipo: "rimas", periodo: "madrugada",
    local: "Orla do Rio Uruguai (exemplo)", horario: "sábado, 0h30", idade: 18, vao: 7, interesse: 11 },
  { id: "feira", titulo: "Feira de artesanato", tipo: "cultura", periodo: "dia",
    local: "Praça Barão do Rio Branco (exemplo)", horario: "domingo, 10h", idade: 0,
    vao: 27, interesse: 39 }
];

/* Estabelecimentos de EXEMPLO, sem nome real, endereço ou horário real. */
const ESTABELECIMENTOS_EXEMPLO = [
  { nome: "Cafeteria (exemplo)", periodo: "dia", idade: 0, detalhe: "Café e lanches durante o dia.",
    horario: "Horário de exemplo: 8h às 18h" },
  { nome: "Loja do Centro (exemplo)", periodo: "dia", idade: 0, detalhe: "Comércio em horário comercial.",
    horario: "Horário de exemplo: 9h às 18h" },
  { nome: "Restaurante (exemplo)", periodo: "noite", idade: 0, detalhe: "Jantar e encontro com a galera.",
    horario: "Horário de exemplo: 18h às 23h" },
  { nome: "Bar com música (exemplo)", periodo: "noite", idade: 18, detalhe: "Música ao vivo à noite, com bebida alcoólica. Só para maiores de 18 anos.",
    horario: "Horário de exemplo: 19h à 0h" },
  { nome: "Lanchonete da madrugada (exemplo)", periodo: "madrugada", idade: 18,
    detalhe: "Lanche depois do rolê.", horario: "Horário de exemplo: 0h às 5h" }
];

/* Pontos turísticos reais da cidade (sem foto até confirmar uma foto do
   lugar exato com uso liberado). Contagens de exemplo. */
const TURISMO = [
  { id: "praca", nome: "Praça Barão do Rio Branco", idade: 0, detalhe: "O coração do Centro, ponto de encontro da cidade.", vao: 54, interesse: 80 },
  { id: "parcao", nome: "Parcão", idade: 0, detalhe: "Parque para caminhada, esporte e mate com a galera.", vao: 38, interesse: 52 },
  { id: "ponte", nome: "Ponte Internacional", idade: 0, detalhe: "A ponte sobre o Rio Uruguai, ligando Uruguaiana a Paso de los Libres.", vao: 61, interesse: 90 },
  { id: "orla", nome: "Orla do Rio Uruguai", idade: 0, detalhe: "Pôr do sol na beira do rio.", vao: 47, interesse: 73 },
  { id: "teatro-rosalina", nome: "Teatro Municipal Rosalina Pandolfo Lisboa", idade: 0, detalhe: "Palco de peças, palestras e formaturas da cidade.", vao: 22, interesse: 34 },
  { id: "catedral", nome: "Catedral Sant'Ana", idade: 0, detalhe: "Marco histórico e religioso no Centro.", vao: 15, interesse: 21 }
];
const ARREDORES = [
  { id: "sossego", nome: "Bodega Sossego", idade: 18, detalhe: "Vinícola nos arredores de Uruguaiana; degustação de vinho só para maiores de 18 anos, com agendamento.", vao: 13, interesse: 29 },
  { id: "libres", nome: "Paso de los Libres", idade: 0, detalhe: "A cidade argentina do outro lado da ponte.", vao: 44, interesse: 66 },
  { id: "sanchuri", nome: "Barragem Sanchuri", idade: 0, detalhe: "Passeio de natureza nos arredores da cidade.", vao: 10, interesse: 18 },
  { id: "formosa", nome: "Praia da Formosa", idade: 0, detalhe: "Banho de rio nos dias de calor.", vao: 19, interesse: 31 }
];

const CHAVE_ESTADO = "bora-uruguaiana-v1";
const MAX_ANUNCIOS_LOCAIS = 20;

/* Tudo que volta do armazenamento do aparelho é tratado como não confiável:
   só entra no estado o que passar nestas conferências (tipo, tamanho e
   valores permitidos). Isso impede que um dado adulterado no aparelho vire
   HTML/script na tela ou quebre o aplicativo. */
function textoLimpo(valor, maximo) {
  return typeof valor === "string" ? valor.replace(/\s+/g, " ").trim().slice(0, maximo) : "";
}
function idSeguro(valor) {
  return typeof valor === "string" && /^[a-z0-9-]{1,60}$/.test(valor) ? valor : null;
}
function contagemSegura(valor) {
  const n = Number(valor);
  return Number.isFinite(n) ? Math.min(100000, Math.max(0, Math.floor(n))) : 0;
}
function anuncioSeguro(bruto) {
  if (!bruto || typeof bruto !== "object") return null;
  const id = idSeguro(bruto.id);
  const titulo = textoLimpo(bruto.titulo, 80);
  const local = textoLimpo(bruto.local, 110);
  const horario = textoLimpo(bruto.horario, 30);
  if (!id || titulo.length < 3 || local.length < 3 || horario.length < 3) return null;
  if (!Object.prototype.hasOwnProperty.call(TIPOS, bruto.tipo)) return null;
  if (!Object.prototype.hasOwnProperty.call(PERIODOS, bruto.periodo)) return null;
  return { id, titulo, local, horario, tipo: bruto.tipo, periodo: bruto.periodo,
           idade: idadeSegura(bruto.idade),
           vao: contagemSegura(bruto.vao), interesse: contagemSegura(bruto.interesse) };
}
function estadoSeguro(bruto) {
  const limpo = { marcas: {}, anuncios: [], conta: null, faixa: null, responsavel: false };
  if (!bruto || typeof bruto !== "object") return limpo;
  if (bruto.marcas && typeof bruto.marcas === "object") {
    for (const [id, marca] of Object.entries(bruto.marcas)) {
      if (idSeguro(id) && (marca === "vou" || marca === "interesse")) limpo.marcas[id] = marca;
    }
  }
  if (Array.isArray(bruto.anuncios)) {
    const vistos = new Set();
    for (const item of bruto.anuncios) {
      const anuncio = anuncioSeguro(item);
      if (anuncio && !vistos.has(anuncio.id)) { vistos.add(anuncio.id); limpo.anuncios.push(anuncio); }
      if (limpo.anuncios.length >= MAX_ANUNCIOS_LOCAIS) break;
    }
  }
  if (bruto.faixa === "14-17" || bruto.faixa === "18+") limpo.faixa = bruto.faixa;
  limpo.responsavel = bruto.responsavel === true;
  if (bruto.conta && typeof bruto.conta === "object") {
    const tipo = bruto.conta.tipo === "empresa" ? "empresa" : "pf";
    const nome = textoLimpo(bruto.conta.nome, 60);
    /* O e-mail não é guardado nesta etapa (minimização de dados). */
    if (nome.length >= 2) {
      limpo.conta = { tipo, nome, faixa: limpo.faixa,
        estabelecimento: textoLimpo(bruto.conta.estabelecimento, 80),
        horarios: textoLimpo(bruto.conta.horarios, 120) };
    }
  }
  return limpo;
}
function lerEstado() {
  try { return estadoSeguro(JSON.parse(localStorage.getItem(CHAVE_ESTADO))); }
  catch (e) { return estadoSeguro(null); }
}
function salvarEstado(estado) {
  try { localStorage.setItem(CHAVE_ESTADO, JSON.stringify(estadoSeguro(estado))); }
  catch (e) { /* sem armazenamento */ }
}
let estado = lerEstado();
/* Quem declarou 18+ vê tudo; 14-17 e quem não declarou só veem Livre/14+.
   Como a faixa não distingue 14 de 17, 16+ também fica oculto por proteção. */
function podeVerIdade(idade) {
  return estado.faixa === "18+" || idadeSegura(idade) <= 14;
}

/* Filtro de palavrões e abuso básico desta etapa (a moderação de verdade,
   no servidor, entra com o backend). Compara sem acento e desfaz truques
   comuns de escrita, como trocar letra por número. */
const PALAVROES = ["merda", "porra", "caralho", "puta", "puto", "viado", "buceta",
  "cuzao", "fodase", "foda", "cacete", "desgraca", "arrombado", "corno",
  "babaca", "idiota", "otario", "lixo humano"];
function normalizar(texto) {
  return String(texto).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/0/g, "o").replace(/1/g, "i").replace(/3/g, "e").replace(/4/g, "a")
    .replace(/5/g, "s").replace(/7/g, "t").replace(/@/g, "a").replace(/\$/g, "s")
    .replace(/[^a-z ]/g, " ").replace(/\s+/g, " ").trim();
}
function temPalavrao(texto) {
  const t = " " + normalizar(texto) + " ";
  const colado = t.replace(/ /g, "");
  return PALAVROES.some(p => t.includes(" " + p + " ") || colado.includes(p.replace(/ /g, "")));
}
/* Anúncio público não é lugar de dado pessoal nem de link: barra endereço de
   site, e-mail, telefone e número de documento digitados nos campos. */
function temDadoPessoalOuLink(texto) {
  const t = String(texto);
  if (/(https?:\/\/|www\.|\.com\b|\.br\b|@)/i.test(t)) return true;
  const digitos = t.replace(/\D/g, "");
  return digitos.length >= 8;
}
function escapar(texto) {
  return String(texto).replace(/[&<>"']/g, c => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  }[c]));
}

function botoes(id, vao, interesse) {
  const marca = estado.marcas[id];
  const totalVao = vao + (marca === "vou" ? 1 : 0);
  const totalInteresse = interesse + (marca === "interesse" ? 1 : 0);
  return `<div class="acoes">
      <button type="button" data-marcar="vou" data-id="${escapar(id)}" aria-pressed="${marca === "vou"}" class="${marca === "vou" ? "marcado-vou" : ""}">Vou ir</button>
      <button type="button" data-marcar="interesse" data-id="${escapar(id)}" aria-pressed="${marca === "interesse"}" class="${marca === "interesse" ? "marcado-interesse" : ""}">Tenho interesse</button>
    </div>
    <p class="contagem">${totalVao} pessoas irão · ${totalInteresse} têm interesse <span>(exemplo)</span></p>`;
}

let filtroPeriodo = "todos";
let filtroTipo = "todos";

function desenharRoles() {
  const todos = ROLES_EXEMPLO.concat(estado.anuncios);
  const visiveis = todos.filter(r => podeVerIdade(r.idade) &&
    (filtroPeriodo === "todos" || r.periodo === filtroPeriodo) &&
    (filtroTipo === "todos" || r.tipo === filtroTipo));
  document.getElementById("lista-roles").innerHTML = visiveis.map(r => `
    <article class="cartao">
      <span class="etiqueta cat-${escapar(r.tipo)}">${escapar(TIPOS[r.tipo] || "")}</span>
      <span class="etiqueta periodo-${escapar(r.periodo)}">${escapar(PERIODOS[r.periodo] || "")}</span>
      ${seloIdade(r.idade)}
      <h3>${escapar(r.titulo)}</h3>
      <p class="meta">${escapar(r.local)}</p>
      <p class="meta">${escapar(r.horario)}</p>
      ${botoes(r.id, r.vao || 0, r.interesse || 0)}
    </article>`).join("");
  document.getElementById("roles-vazio").hidden = visiveis.length > 0;
}

function desenharEstabelecimentos() {
  for (const periodo of ["dia", "noite", "madrugada"]) {
    document.getElementById("estab-" + periodo).innerHTML =
      ESTABELECIMENTOS_EXEMPLO.filter(e => e.periodo === periodo && podeVerIdade(e.idade)).map(e => `
        <article class="cartao">
          <h4>${escapar(e.nome)} ${seloIdade(e.idade)}</h4>
          <p class="meta">${escapar(e.detalhe)}</p>
          <p class="meta">${escapar(e.horario)}</p>
        </article>`).join("");
  }
}

function desenharLugares(elementoId, lugares) {
  document.getElementById(elementoId).innerHTML = lugares.filter(l => podeVerIdade(l.idade)).map(l => `
    <article class="cartao">
      <div class="foto" role="img" aria-label="Foto de ${escapar(l.nome)} em breve">Foto em breve</div>
      <h3>${escapar(l.nome)} ${seloIdade(l.idade)}</h3>
      <p class="meta">${escapar(l.detalhe)}</p>
      ${botoes(l.id, l.vao, l.interesse)}
    </article>`).join("");
}

function desenharTudo() {
  desenharRoles();
  desenharEstabelecimentos();
  desenharLugares("lista-turismo", TURISMO);
  desenharLugares("lista-arredores", ARREDORES);
}

document.addEventListener("click", evento => {
  const botao = evento.target.closest("[data-marcar]");
  if (botao) {
    const id = botao.dataset.id;
    const marca = botao.dataset.marcar;
    estado.marcas[id] = estado.marcas[id] === marca ? undefined : marca;
    if (!estado.marcas[id]) delete estado.marcas[id];
    salvarEstado(estado);
    desenharTudo();
    return;
  }
  const fp = evento.target.closest(".filtro-periodo");
  if (fp) {
    filtroPeriodo = fp.dataset.periodo;
    document.querySelectorAll(".filtro-periodo").forEach(b => b.classList.toggle("ativo", b === fp));
    desenharRoles();
    return;
  }
  const ft = evento.target.closest(".filtro-tipo");
  if (ft) {
    filtroTipo = ft.dataset.tipo;
    document.querySelectorAll(".filtro-tipo").forEach(b => b.classList.toggle("ativo", b === ft));
    desenharRoles();
    return;
  }
  const fc = evento.target.closest(".filtro-conta");
  if (fc) {
    document.querySelectorAll(".filtro-conta").forEach(b => b.classList.toggle("ativo", b === fc));
    const empresa = fc.dataset.conta === "empresa";
    document.getElementById("campos-empresa").hidden = !empresa;
    document.getElementById("rotulo-nome").firstChild.textContent =
      empresa ? "Nome da pessoa responsável " : "Teu nome ou apelido ";
  }
});

document.getElementById("form-anuncio").addEventListener("submit", evento => {
  evento.preventDefault();
  const dados = new FormData(evento.target);
  const titulo = textoLimpo(String(dados.get("titulo") || ""), 80);
  const local = textoLimpo(String(dados.get("local") || ""), 80);
  const horario = textoLimpo(String(dados.get("horario") || ""), 30);
  const msg = document.getElementById("anuncio-msg");
  if (titulo.length < 3 || local.length < 3 || horario.length < 3) {
    msg.textContent = "Preenche nome, local e horário do rolê para continuar.";
    return;
  }
  if (temPalavrao(titulo + " " + local)) {
    msg.textContent = "O texto tem palavrão. Ajusta e tenta de novo.";
    return;
  }
  if (temDadoPessoalOuLink(titulo + " " + local + " " + horario)) {
    msg.textContent = "Não coloca telefone, documento, e-mail ou link no anúncio. Usa só o nome do lugar e o horário.";
    return;
  }
  let idadeAnuncio = idadeSegura(dados.get("idade"));
  if (dados.get("bebida")) idadeAnuncio = 18;
  if (String(dados.get("periodo")) === "madrugada") idadeAnuncio = Math.max(idadeAnuncio, 18);
  if (estado.faixa !== "18+" && idadeAnuncio > 14) {
    msg.textContent = "Rolê 16+/18+, de madrugada ou com bebida só pode ser anunciado por quem tem 18 anos ou mais. Declara tua faixa etária na seção Conta.";
    return;
  }
  const anuncio = anuncioSeguro({
    id: "anuncio-" + Date.now(),
    titulo,
    tipo: String(dados.get("tipo")),
    periodo: String(dados.get("periodo")),
    idade: idadeAnuncio,
    local: local + " (anúncio de exemplo)",
    horario,
    vao: 0, interesse: 0
  });
  if (!anuncio) {
    msg.textContent = "Confere os campos do anúncio e tenta de novo.";
    return;
  }
  estado.anuncios = [anuncio].concat(estado.anuncios).slice(0, MAX_ANUNCIOS_LOCAIS);
  salvarEstado(estado);
  evento.target.reset();
  filtroPeriodo = "todos"; filtroTipo = "todos";
  document.querySelectorAll(".filtro-periodo,.filtro-tipo").forEach(b =>
    b.classList.toggle("ativo", b.dataset.periodo === "todos" || b.dataset.tipo === "todos"));
  desenharRoles();
  msg.textContent = "Anúncio de exemplo publicado na lista de rolês (sem cobrança nesta versão).";
  document.getElementById("roles").scrollIntoView({ behavior: "smooth" });
});

document.getElementById("form-conta").addEventListener("submit", evento => {
  evento.preventDefault();
  const dados = new FormData(evento.target);
  const tipo = document.querySelector(".filtro-conta.ativo").dataset.conta === "empresa" ? "empresa" : "pf";
  const nome = textoLimpo(String(dados.get("nome") || ""), 60);
  const email = String(dados.get("email") || "").trim();
  const msg = document.getElementById("conta-msg");
  if (nome.length < 2 || temPalavrao(nome)) {
    msg.textContent = "Confere o nome e tenta de novo.";
    return;
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 80) {
    msg.textContent = "Confere o e-mail e tenta de novo.";
    return;
  }
  const problemaIdade = problemaFaixaEtaria(tipo);
  if (problemaIdade) { msg.textContent = problemaIdade; return; }
  /* Minimização: o e-mail é conferido, mas não fica guardado nesta etapa. */
  estado.conta = {
    tipo,
    nome,
    estabelecimento: textoLimpo(String(dados.get("estabelecimento") || ""), 80),
    horarios: textoLimpo(String(dados.get("horarios") || ""), 120)
  };
  salvarEstado(estado);
  msg.textContent =
    "Salvo neste aparelho, sem guardar teu e-mail. O cadastro com login seguro entra na próxima etapa.";
});

document.getElementById("apagar-dados").addEventListener("click", () => {
  estado = estadoSeguro(null);
  if (typeof encerrarSessaoLocal === "function") encerrarSessaoLocal();
  if (typeof mostrarSessao === "function") mostrarSessao("");
  try {
    localStorage.removeItem(CHAVE_ESTADO);
    localStorage.removeItem("bora-uruguaiana-faixa-etaria");
  } catch (e) { /* sem armazenamento */ }
  document.querySelectorAll('input[name="faixa-etaria"]').forEach(r => { r.checked = false; });
  const caixaRespApagar = document.getElementById("responsavel-ciencia");
  if (caixaRespApagar) caixaRespApagar.checked = false;
  desenharTudo();
  if (typeof atualizarBotaoLogin === "function") atualizarBotaoLogin();
  document.getElementById("privacidade-msg").textContent =
    "Pronto: marcações, anúncios de exemplo, nome salvo e sessão foram apagados deste aparelho.";
});

/* --- Faixa etária: idade mínima 14 anos ---
   Só a faixa é guardada neste aparelho (14-17 ou 18+), nunca a data de
   nascimento. Menor de 14 não cria conta. Adolescente (14-17) precisa da
   ciência do responsável; empresa só com 18+. A declaração é uma barreira
   inicial honesta, não uma verificação documental de idade. */
let googleLigado = false;
function faixaSelecionada() {
  const marcado = document.querySelector('input[name="faixa-etaria"]:checked');
  return marcado ? marcado.value : null;
}
function problemaFaixaEtaria(tipoConta) {
  const faixa = faixaSelecionada() || estado.faixa;
  if (!faixa) return "Declara tua faixa etária para continuar: o aplicativo é para 14 anos ou mais.";
  if (faixa === "menor14") return "O Bora, Uruguaiana! é para quem tem 14 anos ou mais, então não dá para criar conta agora.";
  if (tipoConta === "empresa" && faixa !== "18+")
    return "Conta de empresa só para quem tem 18 anos ou mais e pode falar pelo estabelecimento.";
  if (faixa === "14-17") {
    const caixa = document.getElementById("responsavel-ciencia");
    if (!estado.responsavel && !(caixa && caixa.checked))
      return "Marca a caixa confirmando que tua mãe, teu pai ou teu responsável sabe e acompanha teu uso do aplicativo.";
  }
  return "";
}
function atualizarFaixaEtaria() {
  const faixa = faixaSelecionada();
  const caixaResp = document.getElementById("responsavel-caixa");
  const msg = document.getElementById("idade-msg");
  if (caixaResp) caixaResp.hidden = faixa !== "14-17";
  if (faixa === "14-17" || faixa === "18+") {
    estado.faixa = faixa;
    const caixa = document.getElementById("responsavel-ciencia");
    estado.responsavel = faixa === "18+" ? false : !!(caixa && caixa.checked);
    salvarEstado(estado);
  }
  if (msg) {
    if (faixa === "menor14") msg.textContent = "O aplicativo é para 14 anos ou mais: não dá para criar conta agora. Volta quando fizer 14 anos.";
    else if (faixa === "14-17") msg.textContent = "Conta de adolescente: conteúdo 16+/18+ (bebida, noite adulta e madrugada) fica escondido para ti, e não há contato privado com adultos no aplicativo.";
    else if (faixa === "18+") msg.textContent = "Faixa declarada: 18 anos ou mais.";
    else msg.textContent = "";
  }
  desenharTudo();
  atualizarBotaoLogin();
}
function atualizarBotaoLogin() {
  const botao = document.getElementById("login-google");
  if (!botao || sessaoAtual) return;
  if (!googleLigado) return;
  const problema = problemaFaixaEtaria(tipoContaEscolhido());
  botao.disabled = !!problema;
  botao.textContent = "Continuar com Google";
  const msg = document.getElementById("login-msg");
  if (msg && !sessaoAtual) msg.textContent = problema ||
    "Login com Google ligado. Nesta etapa de teste, só contas autorizadas entram.";
}
function prepararFaixaEtaria() {
  document.querySelectorAll('input[name="faixa-etaria"]').forEach(radio => {
    if (estado.faixa && radio.value === estado.faixa) radio.checked = true;
    radio.addEventListener("change", atualizarFaixaEtaria);
  });
  const caixa = document.getElementById("responsavel-ciencia");
  if (caixa) {
    caixa.checked = estado.responsavel === true;
    caixa.addEventListener("change", atualizarFaixaEtaria);
  }
  const caixaResp = document.getElementById("responsavel-caixa");
  if (caixaResp) caixaResp.hidden = estado.faixa !== "14-17";
  document.querySelectorAll(".filtro-conta").forEach(botao =>
    botao.addEventListener("click", () => setTimeout(atualizarBotaoLogin, 0)));
}
prepararFaixaEtaria();

/* Backend Supabase Auth (Google) + página de administrador.
   Sem SDK externo para manter a CSP fechada: chamadas REST diretas ao
   projeto, só com URL + chave publishable. Login OAuth com PKCE (verificador
   guardado só na sessão do navegador), sessão validada antes de usar e
   renovada pelo refresh token. Nenhuma permissão é decidida no aparelho:
   perfil, am_i_admin() e ações admin_* são conferidos no servidor (RLS). */
const BACKEND = (() => {
  const c = window.BORA_BACKEND || {};
  const ok = typeof c.supabaseUrl === "string" &&
    /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(c.supabaseUrl) &&
    typeof c.supabaseAnonKey === "string" && c.supabaseAnonKey.length > 20;
  return ok ? { url: c.supabaseUrl, chave: c.supabaseAnonKey } : null;
})();
const CHAVE_SESSAO = "bora-uruguaiana-sessao-v1";
const CHAVE_PKCE = "bora-uruguaiana-pkce";
const CHAVE_TIPO_CONTA = "bora-uruguaiana-tipo-conta";
const URL_RETORNO_LOGIN = "https://vm79324-glitch.github.io/Role11/";
let sessaoAtual = null;
let perfilAtual = null;
let souAdmin = false;

function sessaoSegura(bruta) {
  if (!bruta || typeof bruta !== "object") return null;
  const access = typeof bruta.access_token === "string" ? bruta.access_token : "";
  const refresh = typeof bruta.refresh_token === "string" ? bruta.refresh_token : "";
  const expira = Number(bruta.expires_at);
  if (access.length < 20 || access.length > 5000 || refresh.length < 10 || refresh.length > 5000) return null;
  if (!Number.isFinite(expira) || expira <= 0) return null;
  const usuario = bruta.user && typeof bruta.user === "object" ? bruta.user : {};
  const meta = usuario.user_metadata && typeof usuario.user_metadata === "object" ? usuario.user_metadata : {};
  return {
    access_token: access,
    refresh_token: refresh,
    expires_at: Math.floor(expira),
    user: {
      id: /^[0-9a-f-]{36}$/i.test(String(usuario.id || "")) ? String(usuario.id) : "",
      email: textoLimpo(String(usuario.email || ""), 120),
      nome: textoLimpo(String(meta.full_name || meta.name || ""), 80)
    }
  };
}
function guardarSessao(sessao) {
  sessaoAtual = sessaoSegura(sessao);
  try {
    if (sessaoAtual) localStorage.setItem(CHAVE_SESSAO, JSON.stringify(sessaoAtual));
    else localStorage.removeItem(CHAVE_SESSAO);
  } catch (e) { /* sem armazenamento */ }
  return sessaoAtual;
}
function lerSessao() {
  try { return sessaoSegura(JSON.parse(localStorage.getItem(CHAVE_SESSAO))); }
  catch (e) { return null; }
}
function encerrarSessaoLocal() {
  sessaoAtual = null; perfilAtual = null; souAdmin = false;
  try {
    localStorage.removeItem(CHAVE_SESSAO);
    sessionStorage.removeItem(CHAVE_PKCE);
  } catch (e) { /* sem armazenamento */ }
  const secaoAdmin = document.getElementById("admin");
  if (secaoAdmin) secaoAdmin.hidden = true;
}
async function chamarBackend(caminho, opcoes) {
  if (!BACKEND) throw new Error("backend-nao-configurado");
  const opts = opcoes || {};
  const cabecalhos = { apikey: BACKEND.chave };
  if (opts.corpo !== undefined) cabecalhos["Content-Type"] = "application/json";
  if (opts.autenticado && sessaoAtual) cabecalhos.Authorization = "Bearer " + sessaoAtual.access_token;
  if (opts.prefer) cabecalhos.Prefer = opts.prefer;
  const resposta = await fetch(BACKEND.url + caminho, {
    method: opts.metodo || "GET",
    headers: cabecalhos,
    body: opts.corpo !== undefined ? JSON.stringify(opts.corpo) : undefined,
    credentials: "omit",
    referrerPolicy: "no-referrer"
  });
  const texto = await resposta.text();
  let dados = null;
  try { dados = texto ? JSON.parse(texto) : null; } catch (e) { dados = null; }
  if (!resposta.ok) {
    const erro = new Error("backend-" + resposta.status);
    erro.status = resposta.status;
    erro.codigo = dados && (dados.code || dados.error_code || dados.error) ? String(dados.code || dados.error_code || dados.error) : "";
    throw erro;
  }
  return dados;
}
function tabelaAusente(erro) {
  return erro && (erro.codigo === "PGRST205" || erro.codigo === "PGRST202" ||
    erro.codigo === "42P01" || erro.codigo === "42883");
}
function base64Url(bytes) {
  let binario = "";
  bytes.forEach(b => { binario += String.fromCharCode(b); });
  return btoa(binario).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function gerarPkce() {
  const aleatorio = new Uint8Array(48);
  crypto.getRandomValues(aleatorio);
  const verificador = base64Url(aleatorio);
  const resumo = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verificador));
  return { verificador, desafio: base64Url(new Uint8Array(resumo)) };
}
function tipoContaEscolhido() {
  const ativo = document.querySelector(".filtro-conta.ativo");
  return ativo && ativo.dataset.conta === "empresa" ? "empresa" : "pf";
}
async function entrarComGoogle() {
  const msg = document.getElementById("login-msg");
  if (!BACKEND) return;
  const problema = problemaFaixaEtaria(tipoContaEscolhido());
  if (problema) { if (msg) msg.textContent = problema; return; }
  atualizarFaixaEtaria();
  try {
    const pkce = await gerarPkce();
    sessionStorage.setItem(CHAVE_PKCE, pkce.verificador);
    localStorage.setItem(CHAVE_TIPO_CONTA, tipoContaEscolhido());
    /* Só a faixa vai para a próxima etapa (perfil no servidor quando a
       coluna existir); data de nascimento nunca é coletada. */
    localStorage.setItem("bora-uruguaiana-faixa-etaria", estado.faixa || "");
    const parametros = new URLSearchParams({
      provider: "google",
      redirect_to: URL_RETORNO_LOGIN,
      code_challenge: pkce.desafio,
      code_challenge_method: "s256"
    });
    window.location.assign(BACKEND.url + "/auth/v1/authorize?" + parametros.toString());
  } catch (e) {
    if (msg) msg.textContent = "Não consegui iniciar o login com Google neste aparelho. Tenta de novo.";
  }
}
async function trocarCodigoPorSessao(codigo) {
  const verificador = sessionStorage.getItem(CHAVE_PKCE) || "";
  sessionStorage.removeItem(CHAVE_PKCE);
  if (!verificador) throw new Error("pkce-ausente");
  const dados = await chamarBackend("/auth/v1/token?grant_type=pkce", {
    metodo: "POST",
    corpo: { auth_code: codigo, code_verifier: verificador }
  });
  return guardarSessao(dados);
}
async function renovarSessaoSePreciso() {
  if (!sessaoAtual) return null;
  const agora = Math.floor(Date.now() / 1000);
  if (sessaoAtual.expires_at > agora + 60) return sessaoAtual;
  const dados = await chamarBackend("/auth/v1/token?grant_type=refresh_token", {
    metodo: "POST",
    corpo: { refresh_token: sessaoAtual.refresh_token }
  });
  return guardarSessao(dados);
}
async function carregarPerfil() {
  perfilAtual = null;
  if (!sessaoAtual || !sessaoAtual.user.id) return null;
  const linhas = await chamarBackend(
    "/rest/v1/profiles?id=eq." + encodeURIComponent(sessaoAtual.user.id) +
    "&select=id,account_type,display_name,status&limit=1",
    { autenticado: true });
  if (Array.isArray(linhas) && linhas.length) {
    perfilAtual = linhas[0];
    return perfilAtual;
  }
  /* Se o gatilho do servidor ainda não criou, cria o perfil mínimo com o
     tipo escolhido antes do login. O servidor continua mandando nas regras. */
  let tipo = "pf";
  try { tipo = localStorage.getItem(CHAVE_TIPO_CONTA) === "empresa" ? "empresa" : "pf"; } catch (e) { /* padrão pf */ }
  const criado = await chamarBackend("/rest/v1/profiles", {
    metodo: "POST",
    autenticado: true,
    prefer: "return=representation",
    corpo: { id: sessaoAtual.user.id, account_type: tipo, display_name: sessaoAtual.user.nome }
  });
  perfilAtual = Array.isArray(criado) && criado.length ? criado[0] : null;
  return perfilAtual;
}
function mostrarSessao(textoPerfil) {
  const caixa = document.getElementById("sessao-google");
  const botao = document.getElementById("login-google");
  if (!caixa || !botao) return;
  if (sessaoAtual) {
    caixa.hidden = false;
    botao.hidden = true;
    document.getElementById("sessao-nome").textContent =
      sessaoAtual.user.nome || "Conta Google conectada";
    document.getElementById("sessao-email").textContent = sessaoAtual.user.email;
    document.getElementById("sessao-perfil").textContent = textoPerfil || "";
  } else {
    caixa.hidden = true;
    botao.hidden = false;
  }
}
async function sairDaConta() {
  const msg = document.getElementById("login-msg");
  try {
    if (sessaoAtual) {
      await chamarBackend("/auth/v1/logout", { metodo: "POST", autenticado: true, corpo: {} });
    }
  } catch (e) { /* encerra local mesmo se a rede falhar */ }
  encerrarSessaoLocal();
  mostrarSessao("");
  atualizarBotaoLogin();
  if (msg) msg.textContent = "Tu saiu da conta neste aparelho.";
}

/* --- Página do administrador (só com confirmação do servidor) --- */
function itemAdmin(titulo, detalhe, botoes) {
  return `<article class="cartao"><h4>${escapar(titulo)}</h4>` +
    `<p class="meta">${escapar(detalhe)}</p>` +
    (botoes ? `<div class="acoes">${botoes}</div>` : "") + `</article>`;
}
function botaoAdmin(acao, id, rotulo) {
  return `<button type="button" data-admin-acao="${escapar(acao)}" data-admin-id="${escapar(id)}">${escapar(rotulo)}</button>`;
}
/* Cada lista do administrador carrega separada: se uma falhar (por exemplo,
   uma tabela ainda sendo aplicada no servidor), as outras continuam na tela
   e só a lista com problema mostra o aviso. */
const SECOES_ADMIN = [
  { id: "admin-usuarios", nome: "usuários",
    caminho: "/rest/v1/profiles?select=id,display_name,account_type,status,created_at&order=created_at.desc&limit=50",
    vazio: "Nenhum usuário ainda.",
    desenhar: usuarios => usuarios.map(u =>
      itemAdmin(u.display_name || "Sem nome",
        (u.account_type === "empresa" ? "Empresa" : "Pessoa física") + " · " +
          (u.status === "blocked" ? "bloqueado" : "ativo"),
        u.id === sessaoAtual.user.id ? "" :
          (u.status === "blocked" ? botaoAdmin("desbloquear", u.id, "Desbloquear")
                                  : botaoAdmin("bloquear", u.id, "Bloquear")))
    ).join("") },
  { id: "admin-denuncias", nome: "denúncias",
    caminho: "/rest/v1/reports?select=id,target_type,target_id,reason,details,status,created_at&status=in.(open,reviewing)&order=created_at.desc&limit=50",
    vazio: "Nenhuma denúncia aberta.",
    desenhar: denuncias => denuncias.map(d =>
      itemAdmin("Denúncia: " + (d.reason || "sem motivo"),
        [d.target_type, d.details || "sem detalhes", d.status].filter(Boolean).join(" · "),
        botaoAdmin("denuncia-resolver", d.id, "Resolver") +
        botaoAdmin("denuncia-descartar", d.id, "Descartar"))
    ).join("") },
  { id: "admin-empresas", nome: "empresas pendentes",
    caminho: "/rest/v1/businesses?select=id,name,category,neighborhood,status,created_at&status=eq.pending&order=created_at.desc&limit=50",
    vazio: "Nenhuma empresa pendente.",
    desenhar: empresas => empresas.map(e =>
      itemAdmin(e.name || "Empresa sem nome",
        [e.category, e.neighborhood].filter(Boolean).join(" · ") || "aguardando revisão",
        botaoAdmin("empresa-aprovar", e.id, "Aprovar") +
        botaoAdmin("empresa-recusar", e.id, "Recusar"))
    ).join("") },
  { id: "admin-conteudo", nome: "conteúdo",
    caminho: "/rest/v1/events?select=id,title,category,period,location_text,status,starts_at&order=created_at.desc&limit=50",
    vazio: "Nenhum rolê ou evento no servidor ainda.",
    desenhar: eventos => eventos.map(ev =>
      itemAdmin(ev.title || "Rolê sem título",
        [TIPOS[ev.category] || ev.category, PERIODOS[ev.period] || ev.period,
         ev.location_text, ev.status].filter(Boolean).join(" · "),
        ev.status === "removed" ? "" : botaoAdmin("evento-remover", ev.id, "Remover"))
    ).join("") }
];
let carregandoAdmin = false;
async function carregarAdmin() {
  if (!souAdmin || carregandoAdmin) return;
  carregandoAdmin = true;
  const msg = document.getElementById("admin-msg");
  const atualizar = document.getElementById("admin-atualizar");
  if (atualizar) atualizar.disabled = true;
  if (msg) msg.textContent = "Atualizando as listas…";
  try {
    const resultados = await Promise.allSettled(
      SECOES_ADMIN.map(secao => chamarBackend(secao.caminho, { autenticado: true })));
    const falhas = [];
    resultados.forEach((resultado, indice) => {
      const secao = SECOES_ADMIN[indice];
      const elemento = document.getElementById(secao.id);
      if (!elemento) return;
      if (resultado.status === "fulfilled" && Array.isArray(resultado.value)) {
        elemento.innerHTML = resultado.value.length
          ? secao.desenhar(resultado.value)
          : "<p class='meta'>" + escapar(secao.vazio) + "</p>";
      } else {
        falhas.push(secao.nome);
        elemento.innerHTML = "<p class='meta'>" + escapar(
          resultado.status === "rejected" && tabelaAusente(resultado.reason)
            ? "Esta lista ainda está sendo preparada no servidor. Tenta atualizar em alguns minutos."
            : "Não consegui carregar esta lista agora. Tenta atualizar; as outras listas não são afetadas."
        ) + "</p>";
      }
    });
    if (msg) {
      if (!falhas.length) msg.textContent = "Listas atualizadas do servidor.";
      else if (falhas.length === SECOES_ADMIN.length)
        msg.textContent = "Não consegui carregar as listas agora. Confere tua conexão e tenta atualizar.";
      else
        msg.textContent = "Atualizei o que deu certo, mas a lista de " +
          falhas.join(", ") + " não carregou desta vez. Tenta atualizar de novo.";
    }
  } finally {
    carregandoAdmin = false;
    if (atualizar) atualizar.disabled = false;
  }
}
const ACOES_ADMIN = {
  "bloquear": { rpc: "admin_block_user", corpo: id => ({ p_user: id, p_reason: null }),
    confirmar: "Bloquear este usuário? Ele não vai poder publicar nem marcar interesse." },
  "desbloquear": { rpc: "admin_unblock_user", corpo: id => ({ p_user: id }),
    confirmar: "Desbloquear este usuário?" },
  "empresa-aprovar": { rpc: "admin_review_business", corpo: id => ({ p_business: id, p_status: "approved" }),
    confirmar: "Aprovar esta empresa para aparecer no aplicativo?" },
  "empresa-recusar": { rpc: "admin_review_business", corpo: id => ({ p_business: id, p_status: "rejected" }),
    confirmar: "Recusar esta empresa?" },
  "evento-remover": { rpc: "admin_remove_event", corpo: id => ({ p_event: id, p_reason: null }),
    confirmar: "Remover este rolê/evento do aplicativo?" },
  "denuncia-resolver": { rpc: "admin_review_report", corpo: id => ({ p_report: id, p_status: "resolved" }),
    confirmar: "Marcar esta denúncia como resolvida?" },
  "denuncia-descartar": { rpc: "admin_review_report", corpo: id => ({ p_report: id, p_status: "dismissed" }),
    confirmar: "Descartar esta denúncia?" }
};
document.addEventListener("click", async evento => {
  const botao = evento.target.closest("[data-admin-acao]");
  if (!botao || !souAdmin) return;
  const acao = ACOES_ADMIN[botao.dataset.adminAcao];
  const id = botao.dataset.adminId;
  if (!acao || !/^[0-9a-f-]{36}$/i.test(id || "")) return;
  if (!window.confirm(acao.confirmar)) return;
  const msg = document.getElementById("admin-msg");
  botao.disabled = true;
  try {
    await renovarSessaoSePreciso();
    await chamarBackend("/rest/v1/rpc/" + acao.rpc, {
      metodo: "POST", autenticado: true, corpo: acao.corpo(id)
    });
    if (msg) msg.textContent = "Feito. A ação ficou registrada no servidor.";
    await carregarAdmin();
  } catch (e) {
    if (msg) msg.textContent = "O servidor não aceitou a ação. Confere se tua conta continua como administrador e tenta de novo.";
    botao.disabled = false;
  }
});

async function prepararConta() {
  const botao = document.getElementById("login-google");
  const msg = document.getElementById("login-msg");
  if (!botao) return;
  botao.addEventListener("click", entrarComGoogle);
  const sair = document.getElementById("logout-google");
  if (sair) sair.addEventListener("click", sairDaConta);
  const atualizar = document.getElementById("admin-atualizar");
  if (atualizar) atualizar.addEventListener("click", carregarAdmin);
  if (!BACKEND) {
    botao.disabled = true;
    botao.textContent = "Continuar com Google — em preparação";
    if (msg) msg.textContent = "Estamos preparando o servidor. Por enquanto, usa a demonstração abaixo.";
    return;
  }
  /* Retorno do Google: troca o código temporário pela sessão (PKCE) e limpa
     o endereço para o código não ficar no histórico. */
  const parametros = new URLSearchParams(window.location.search);
  const codigo = parametros.get("code");
  const erroLogin = parametros.get("error_description") || parametros.get("error");
  if (codigo || erroLogin) {
    window.history.replaceState({}, document.title, window.location.pathname);
  }
  sessaoAtual = lerSessao();
  try {
    if (codigo) sessaoAtual = await trocarCodigoPorSessao(codigo);
    else if (erroLogin) throw new Error("login-cancelado");
    if (sessaoAtual) await renovarSessaoSePreciso();
  } catch (e) {
    encerrarSessaoLocal();
    if (msg) msg.textContent = "O login com Google não foi concluído. Tenta de novo quando quiser.";
  }
  if (sessaoAtual) {
    mostrarSessao("Conferindo teu perfil no servidor…");
    try {
      const usuario = await chamarBackend("/auth/v1/user", { autenticado: true });
      const meta = usuario.user_metadata || {};
      sessaoAtual.user = {
        id: String(usuario.id || sessaoAtual.user.id),
        email: textoLimpo(String(usuario.email || sessaoAtual.user.email), 120),
        nome: textoLimpo(String(meta.full_name || meta.name || sessaoAtual.user.nome), 80)
      };
      guardarSessao(sessaoAtual);
    } catch (e) {
      if (e.status === 401 || e.status === 403) {
        encerrarSessaoLocal();
        mostrarSessao("");
        googleLigado = true;
        atualizarBotaoLogin();
        if (msg) msg.textContent = "Tua sessão venceu. Entra com Google de novo.";
        return;
      }
    }
    let textoPerfil = "Conta Google conectada.";
    try {
      await carregarPerfil();
      if (perfilAtual) {
        textoPerfil = (perfilAtual.account_type === "empresa" ? "Conta de empresa" : "Conta de pessoa física") +
          (perfilAtual.status === "blocked" ? " · bloqueada pelo administrador" : " · ativa");
      }
    } catch (e) {
      textoPerfil = tabelaAusente(e)
        ? "Conta Google conectada. O perfil no servidor ainda está sendo aplicado; tenta de novo em alguns minutos."
        : "Conta Google conectada, mas não consegui ler teu perfil agora.";
    }
    mostrarSessao(textoPerfil);
    /* Administrador: quem decide é o servidor. */
    try {
      souAdmin = (await chamarBackend("/rest/v1/rpc/am_i_admin", {
        metodo: "POST", autenticado: true, corpo: {}
      })) === true;
    } catch (e) { souAdmin = false; }
    const secaoAdmin = document.getElementById("admin");
    if (secaoAdmin) secaoAdmin.hidden = !souAdmin;
    if (souAdmin) {
      if (msg) msg.textContent = "O servidor reconheceu tua conta como administrador. Tua página está no fim desta tela.";
      carregarAdmin();
    }
    return;
  }
  /* Deslogado: só libera o botão se o servidor confirmar o Google ligado. */
  botao.disabled = true;
  botao.textContent = "Continuar com Google — conferindo o servidor…";
  try {
    const estadoServidor = await chamarBackend("/auth/v1/settings");
    googleLigado = !!(estadoServidor && estadoServidor.external &&
      estadoServidor.external.google === true);
    if (googleLigado) {
      atualizarBotaoLogin();
    } else {
      botao.textContent = "Continuar com Google — em configuração";
      if (msg) msg.textContent = "Falta ligar o login com Google no servidor; por enquanto, usa a demonstração abaixo.";
    }
  } catch (e) {
    botao.textContent = "Continuar com Google — sem conexão com o servidor";
    if (msg) msg.textContent = "Não consegui falar com o servidor agora. A demonstração abaixo continua funcionando neste aparelho.";
  }
}
prepararConta();
desenharTudo();

if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("sw.js").catch(() => { /* offline é bônus nesta etapa */ });
  });
}
