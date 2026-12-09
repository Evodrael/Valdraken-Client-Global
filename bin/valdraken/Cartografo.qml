import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Estatua do Cartografo no client Global (02/12/2026, test server). Mesmo arranjo do mod game_cartografo do OTC.
// Carregado pelo PovTimer.qml (hospedeiro dos modulos do Valdraken no minimapa).
//
// O Global nao recebe pacote novo e nao manda nada fora do protocolo da CipSoft. Por isso:
//  - o servidor manda a ModalWindow de sempre ("Estatua do Cartografo", botoes Selecionar/Abrir/Loja/Fechar, uma linha
//    por mapa) e grava o JSON em valdraken_cartografo logo antes;
//  - este modulo vigia o dialogPlaceholder; quando nasce essa janela, pede <loginWebService>?cartografo=<nome>, esconde a
//    janela nativa e mostra a dele;
//  - cada acao responde pela janela nativa: controller.answerButtonClicked(indice do botao, linha do mapa).
//    A ordem das cartas no JSON e a ordem das linhas da ModalWindow (o servidor monta as duas da mesma lista).
// Sem resposta do servidor (ou com numero de mapas diferente), a janela nativa fica, como no client sem o modulo.
//
// JSON: {v, a, c={n,m} corridas, ex, vg=[{n,u,l}], m=[{s, nm, t, nv, p, tp, r, vg, ic, bx, af=[{k,n,g,b,d,ic,c}], rot,
//   op=[{k, r, i, ex, cu, ok, bl, pg, af}]}], lj={es, ss, it=[{k, n, ic, p, ok}]}}
//
// Fase 2 (operacoes e loja dentro da janela): o modulo encadeia as janelas nativas sem mostra-las.
//   operacao: principal "Selecionar"(mapa) -> resumo "Escolher"(op.i) -> confirmacao "Confirmar"
//             (ou, no Extrair/Trocar, a lista de afixos "Extrair"/"Trocar"(linha do afixo))
//             -> o servidor reabre o resumo -> "Mapas" -> a principal volta e o JSON e relido.
//   loja:     principal "Loja" -> loja "Confirmar"(item) -> a loja reabre -> "Mapas" -> principal.
// Qualquer janela fora do esperado aparece normal e o modulo sai da frente.
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property int sel: 0
  property var nativo: null        // a janela nativa (Item) que esta escondida
  property var ctrl: null          // o controller dela
  property Item placeholder: null
  property int confirmar: -1       // indice do mapa na caixa de confirmacao
  property string modo: "afixos"   // afixos | ops | escolher | loja
  property var opSel: null         // operacao que espera a escolha do afixo
  property var confOp: null        // {op, af, ai}: confirmacao de operacao aberta
  property int confLoja: -1        // item da loja na confirmacao
  property var cadeia: null        // {tipo, passo, ...}: respondendo as janelas nativas
  property var escondido: null     // janela nativa escondida durante a cadeia
  property string selSemente: ""
  property int escolhaAbrir: 0     // linha da janela de revisita: 0 = o proprio mapa, k = rv[k-1]
  property string dicaIcone: ""    // afixo debaixo do mouse na confirmacao
  readonly property string titulo: "Estatua do Cartografo"
  readonly property color dourado: "#f2d38a"
  readonly property color cinza: "#c0c0c0"
  readonly property color apagado: "#8a8a8a"

  onVisibleChanged: if (!visible) fecharSemAcao()

  // ---------------------------------------------------------------- endereco do servidor (conf/config.ini)
  Component.onCompleted: {
    var exe = Qt.application.arguments[0].split(String.fromCharCode(92)).join("/");
    var dir = exe.substring(0, exe.lastIndexOf("/"));
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var m = String(x.responseText).match(/loginWebService=(\S+)/);
      if (m) raiz.base = m[1];
    };
    x.open("GET", "file:///" + dir.substring(0, dir.lastIndexOf("/") + 1) + "conf/config.ini");
    x.send();
  }

  function nome() {
    var t = win ? win.title : "", i = t.lastIndexOf(" - ");
    return i < 0 ? "" : t.substring(i + 3);
  }

  // ---------------------------------------------------------------- vigia da ModalWindow da Estatua
  function acharPorNome(item, nomeObj, fundo) {
    if (!item || fundo > 40) return null;
    if (item.objectName === nomeObj) return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = acharPorNome(filhos[i], nomeObj, fundo + 1);
      if (r) return r;
    }
    return null;
  }

  Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: raiz.placeholder === null
    onTriggered: if (raiz.win && raiz.win.contentItem) raiz.placeholder = raiz.acharPorNome(raiz.win.contentItem, "dialogPlaceholder", 0)
  }

  Connections {
    target: raiz.placeholder
    ignoreUnknownSignals: true
    function onChildrenChanged() { vigia.restart() }
  }

  property var jaVisto: null

  function ehPrincipal(c) {
    return c && c.dialogTitle === titulo && typeof c.dialogText === "string" && (c.dialogText.indexOf("Mapas da mochila") === 0 || c.dialogText.indexOf("Mapas em uso") === 0);
  }

  // devolve o Item cuja propriedade controller e uma ModalWindow da Estatua (principal = so a lista de mapas)
  function janelaDaEstatua(item, fundo, principal, tit) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    // o client reaproveita o Item e o controller da janela: a fechada so fica invisivel
    if (c && item.visible !== false && c.dialogTitle === (tit || titulo) && (!principal || ehPrincipal(c)))
      return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = janelaDaEstatua(filhos[i], fundo + 1, principal, tit);
      if (r) return r;
    }
    return null;
  }

  // ---------------------------------------------------------------- cadeia de janelas nativas (fase 2)
  function temBotao(c, rotulo) {
    var bs = c ? c.answerButtons : null;
    if (!bs) return -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === rotulo) return i;
    return -1;
  }

  function responderEm(c, rotulo, linha) {
    var b = temBotao(c, rotulo);
    if (b < 0) return false;
    try { c.answerButtonClicked(b, linha); } catch (e) { return false; }
    relogio.restart();
    return true;
  }

  // a cadeia saiu do trilho: mostra a janela nativa que estiver ai e sai da frente
  function largarCadeia() {
    relogio.stop();
    if (escondido) { try { escondido.opacity = 1; escondido.enabled = true; } catch (e) {} }
    escondido = null;
    cadeia = null;
    aberto = false;
    nativo = null;
    ctrl = null;
  }

  function iniciarCadeia(c, rotulo, linha) {
    var m = mapa(sel);
    selSemente = m ? String(m.s) : "";
    var alvo = ctrl;
    cadeia = c;
    nativo = null;
    ctrl = null;
    if (!responderEm(alvo, rotulo, linha)) largarCadeia();
  }

  // a janela nativa pela assinatura (texto + botoes): o client pode reaproveitar o mesmo controller
  function assinatura(c) {
    var bs = c && c.answerButtons ? c.answerButtons : [], r = [];
    for (var i = 0; i < bs.length; i++) r.push(String(bs[i]));
    return String(c ? c.dialogText : "") + "|" + r.join(",");
  }

  function seguirCadeia(item) {
    if (!item) return;                     // entre uma janela e outra
    var c = item.controller, k = cadeia;
    if (!c) return;
    var sig = assinatura(c);
    if (ehPrincipal(c)) {
      // a principal do comeco ainda pode estar na tela; so conta a que volta no fim
      // ("fim": Ascender e Dissolver voltam direto para a lista, sem o resumo)
      if (k.passo !== "principal" && k.passo !== "fim") return;
    } else if (sig === k.sig) {
      return;
    }
    k.sig = sig;
    if (ehPrincipal(c)) {                 // fim: relê o JSON e volta a janela
      relogio.stop();
      cadeia = null;
      escondido = null;
      jaVisto = c;
      carregar(item, true);
      return;
    }
    item.opacity = 0;
    item.enabled = false;
    escondido = item;
    var ok = false;
    if (k.tipo === "op") {
      if (k.passo === "ops" && temBotao(c, "Escolher") >= 0) {
        k.passo = "confirmar";
        ok = responderEm(c, "Escolher", k.op.i);
      } else if (k.passo === "confirmar" && k.op.af) {
        var rot = k.op.k === "trocar" ? "Trocar" : "Extrair";
        k.passo = "fim";
        ok = responderEm(c, rot, k.ai);
      } else if (k.passo === "confirmar" && temBotao(c, "Confirmar") >= 0) {
        k.passo = "fim";
        ok = responderEm(c, "Confirmar", -1);
      } else if (k.passo === "fim" && temBotao(c, "Mapas") >= 0) {
        k.passo = "principal";
        ok = responderEm(c, "Mapas", -1);
      }
    } else if (k.tipo === "abrir") {
      // a principal ja respondeu "Abrir"; o servidor pergunta a categoria em "Path of Valdraken"
      if (k.passo === "revisita" && c.dialogTitle === "Path of Valdraken" && temBotao(c, "Abrir") >= 0) {
        ok = responderEm(c, "Abrir", k.row);
        if (ok) {
          relogio.stop();
          item.opacity = 1; item.enabled = true;   // o client reaproveita o Item: nao deixar a proxima janela invisivel
          cadeia = null; escondido = null; aberto = false; nativo = null; ctrl = null;
          return;
        }
      }
    } else if (k.tipo === "loja") {
      if (k.passo === "loja" && temBotao(c, "Confirmar") >= 0) {
        k.passo = "fim";
        ok = responderEm(c, "Confirmar", k.row);
      } else if (k.passo === "fim" && temBotao(c, "Mapas") >= 0) {
        k.passo = "principal";
        ok = responderEm(c, "Mapas", -1);
      }
    }
    if (!ok) largarCadeia();
  }

  // operacao que falhou no servidor (falta material, mapa mudou): nenhuma janela volta
  Timer {
    id: relogio
    interval: 4000
    onTriggered: if (raiz.cadeia) raiz.largarCadeia()
  }

  // olha tambem por tempo: o client reaproveita o Item da janela, entao os filhos do placeholder nem sempre mudam
  Timer {
    interval: 200; repeat: true
    running: raiz.placeholder !== null
    onTriggered: vigia.restart()
  }

  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      if (raiz.cadeia) {
        var j = raiz.janelaDaEstatua(raiz.placeholder, 0, false);
        if (!j && raiz.cadeia.tipo === "abrir") j = raiz.janelaDaEstatua(raiz.placeholder, 0, false, "Path of Valdraken");
        raiz.seguirCadeia(j);
        return;
      }
      var item = raiz.janelaDaEstatua(raiz.placeholder, 0, true);
      if (!item) {
        // a janela nativa sumiu (respondida ou fechada pelo servidor): a nossa vai junto
        if (raiz.aberto && raiz.nativo) { raiz.aberto = false; raiz.nativo = null; raiz.ctrl = null; }
        raiz.jaVisto = null;
        return;
      }
      if (item.controller === raiz.jaVisto) return;
      raiz.jaVisto = item.controller;
      raiz.carregar(item);
    }
  }

  // depois = a volta de uma operacao: a janela ja esta aberta e fica no mesmo mapa e no mesmo modo
  function carregar(item, depois) {
    var n = nome();
    if (base.length === 0 || n.length === 0) { if (depois) raiz.aberto = false; return; }
    var c = item.controller;
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      // a lista da janela nativa tem de bater com as cartas (mesma ordem, mesmo tamanho)
      var linhas = c.selectionList ? c.selectionList.length : 0;
      if (!d || d.v !== 1 || !d.m || linhas !== d.m.length) {
        if (depois) { raiz.aberto = false; raiz.nativo = null; raiz.ctrl = null; }
        return;
      }
      raiz.dados = d;
      raiz.ctrl = c;
      raiz.nativo = item;
      item.opacity = 0;
      item.enabled = false;
      var s = 0;
      if (depois) {
        for (var i = 0; i < d.m.length; i++) if (String(d.m[i].s) === raiz.selSemente) s = i;
        if (raiz.modo === "escolher") raiz.modo = "ops";
      } else {
        raiz.modo = "afixos";
      }
      // sem mapa na mochila (09/12/2026): a Estatua vira a loja
      if (d.m.length === 0) {
        raiz.modo = "loja";
      } else if (!depois) {
        // use no mapa perto da Estatua (02/12/2026): o servidor diz qual mapa vem selecionado
        if (d.sel !== undefined && d.sel !== null)
          for (var k2 = 0; k2 < d.m.length; k2++) if (String(d.m[k2].s) === String(d.sel)) s = k2;
      }
      raiz.sel = s;
      raiz.opSel = null;
      raiz.confOp = null;
      raiz.confLoja = -1;
      raiz.confirmar = -1;
      raiz.aberto = true;
    };
    x.open("GET", base + "?cartografo=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  // ---------------------------------------------------------------- respostas pela janela nativa
  function botao(rotulo) {
    var bs = ctrl ? ctrl.answerButtons : null;
    if (!bs) return -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === rotulo) return i;
    return -1;
  }

  function responder(rotulo, linha) {
    var b = botao(rotulo);
    var c = ctrl;
    aberto = false;
    nativo = null;
    ctrl = null;
    if (c && b >= 0) {
      try { c.answerButtonClicked(b, linha); } catch (e) {}
    }
  }

  function fecharSemAcao() {
    if (cadeia) return;                    // esperando o servidor
    if (aberto && ctrl) responder("Fechar", -1);
    else aberto = false;
  }

  // ---------------------------------------------------------------- operacoes e loja (fase 2)
  function opsVisiveis(m) {
    var r = [], l = m && m.op ? m.op : [];
    for (var i = 0; i < l.length; i++) if (l[i].k !== "afixos") r.push(l[i]);
    return r;
  }

  function estadoOp(op) {
    if (op.ok) return ["pronto", "#8fd16a"];
    var cu = op.cu || [];
    for (var i = 0; i < cu.length; i++) if (String(cu[i]).indexOf("FALTA") >= 0) return ["falta material", "#ff6a6a"];
    return ["travado", "#ff6a6a"];
  }

  function textoOp(m, op, af) {
    if (!m || !op) return "";
    var t = [op.r + " - " + m.nm + " " + m.p, ""];
    if (af) t.push("Afixo: " + af.n);
    var ex = op.ex || [], cu = op.cu || [];
    for (var i = 0; i < ex.length; i++) t.push(ex[i]);
    if (cu.length) { t.push(""); t.push("Custo:"); for (var j = 0; j < cu.length; j++) t.push(cu[j]); }
    if (op.bl && op.bl.length) { t.push(""); t.push(op.bl); }
    return t.join("\n");
  }

  function clicarOp(op) {
    dicaIcone = "";
    if (op.af) { opSel = op; modo = "escolher"; }
    else confOp = { op: op, af: null, ai: -1 };
  }

  function executarOp() {
    var c = confOp;
    confOp = null;
    if (!c || !c.op.ok || !ctrl) return;
    if (modo === "escolher") modo = "ops";
    iniciarCadeia({ tipo: "op", passo: "ops", op: c.op, ai: c.ai, ultimo: ctrl }, "Selecionar", sel);
  }

  function comprar() {
    var i = confLoja;
    confLoja = -1;
    var it = dados && dados.lj ? dados.lj.it[i] : null;
    if (!it || !it.ok || !ctrl) return;
    iniciarCadeia({ tipo: "loja", passo: "loja", row: i, ultimo: ctrl }, "Loja", -1);
  }

  // ---------------------------------------------------------------- regras de exibicao (iguais ao OTC)
  readonly property var tipos: ({
    corrompido: ["Corrompido", "#c86bd8"],
    rush: ["Rush", "#ff7a7a"],
    fenda: ["Fenda de Ônix", "#ffb347"],
    fendac: ["Fenda Corrompida", "#c86bd8"]
  })
  readonly property var corGrupo: ({ criatura: "#ff9c6b", ambiente: "#7fc8ff", jogador: "#f2d38a", especial: "#b6e36b" })

  // o JSON manda tabela vazia como {} ou []: sempre lista
  // 09/12/2026: o que passa por um Repeater (modelData) vira QVariantMap e a lista de dentro vira
  // QVariantList, que nao e Array: sem isto os custos e os bosses sumiam da janela
  function ehLista(v) { return Array.isArray(v) || (!!v && typeof v === "object" && typeof v.length === "number"); }
  function lista(v) {
    if (Array.isArray(v)) return v;
    if (!ehLista(v)) return [];
    var r = [];
    for (var i = 0; i < v.length; i++) r.push(v[i]);
    return r;
  }
  readonly property var riscos: [["tranquilo", "#8fd16a"], ["desafio", "#f2d38a"], ["perigo", "#ff6a6a"]]
  function risco(rk) {
    if (!rk) return null;
    var n = Number(rk.n);
    return riscos[(n >= 0 && n <= 2) ? n : 1];
  }
  function previsaoOp(op, af) {
    if (!op) return "";
    var r = [];
    if (af) r.push("Afixo: " + af.n);
    var ad = lista(op.ad);
    for (var i = 0; i < ad.length; i++) r.push(ad[i]);
    if (af && op.pa && op.pa[af.k]) r.push(op.pa[af.k]);
    return r.join("\n");
  }
  function corpoOp(op) {
    if (!op) return "";
    var r = [], ex = lista(op.ex);
    for (var i = 0; i < ex.length; i++) r.push(ex[i]);
    if (!ehLista(op.cc)) {          // servidor antigo: custo em texto
      var cu = lista(op.cu);
      if (cu.length) { r.push(""); r.push("Custo:"); for (var j = 0; j < cu.length; j++) r.push(cu[j]); }
    }
    return r.join("\n");
  }
  function avisoOp(op) {
    if (!op) return "";
    var r = [], cx = lista(op.cx);
    for (var i = 0; i < cx.length; i++) r.push(cx[i].t);
    if (!op.ok && op.bl && op.bl.length && ehLista(op.cc)) r.push(op.bl);
    if (!ehLista(op.cc) && op.bl && op.bl.length) r.push(op.bl);
    return r.join("\n");
  }
  function dicaAfixo(a) {
    var b = Number(a.b) || 0;
    return a.n + (b > 0 ? "  +" + b + "%" : "") + (a.c === 1 ? "  (corrupção)" : "") + "  -  " + (a.d || "");
  }

  function mapa(i) { return dados && dados.m && i >= 0 && i < dados.m.length ? dados.m[i] : null; }
  function livres() { return dados && dados.c ? Number(dados.c.n) || 0 : 0; }
  function porDia() { return dados && dados.c ? Number(dados.c.m) || 0 : 0; }

  function motivoNaoAbre(m) {
    if (!m) return "Escolha um mapa.";
    if (dados.ex) return "Você já está numa expedição.";
    if (typeof m.x === "string" && m.x.length) return m.x;
    if (livres() <= 0) return "As corridas de hoje acabaram. Elas voltam à meia-noite.";
    if (m.vg === "guardado") return "Mapa guardado: a categoria dele não tem vaga.";
    if (m.tp === "corrompido" && (Number(m.r) || 0) <= 0) return "Este mapa corrompido já cumpriu as corridas.";
    return "";
  }

  function textoVagas() {
    var r = [], v = dados ? (dados.vg || []) : [];
    for (var i = 0; i < v.length; i++) r.push(v[i].n + " " + v[i].u + "/" + v[i].l);
    if (r.length) return r.join("   ");
    // sem vagas desde 09/12/2026: so a mochila e as corridas do dia
    var c = dados && dados.c ? dados.c.m : 3;
    return "Só os mapas da mochila aparecem aqui. Arraste um mapa até um slot livre: " + c + " corridas por dia, em qualquer mapa.";
  }
  function tituloVagas() {
    var v = dados ? (dados.vg || []) : [];
    return v.length ? "Mapas em uso" : "Mapas da mochila: " + (dados ? (dados.m || []).length : 0);
  }

  function pedirAbrir(i) {
    var m = mapa(i);
    if (!m || motivoNaoAbre(m).length) return;
    escolhaAbrir = 0;
    confirmar = i;
  }

  // ------------------------------------------------ Selo de Corrupcao (08/12/2026)
  // o servidor manda cz so para nemesis comum: "" = pode corromper, texto = por que nao.
  // Na janela nativa "Path of Valdraken" a linha da corrupcao e a ULTIMA (depois das revisitas),
  // entao o indice da escolha aqui e o mesmo da linha la: rv.length + 1.
  readonly property color roxo: "#c86bd8"
  function temSelo(m) { return !!(m && typeof m.cz === "string" && dados && dados.sl); }
  function linhaSelo(m) { return lista(m ? m.rv : null).length + 1; }
  function material() {
    var r = dados ? lista(dados.mt).slice() : [];
    var sl = dados ? dados.sl : null;
    if (sl) {
      // sem fragmentos desde 08/12/2026: o selo cai direto (ch% por nemesis concluida)
      var n = Number(sl.n) || 0;
      r.push({ ic: sl.ic, q: n, t: String(n),
        n: "Selos de Corrupção " + n + " (cada nemesis concluída tem " + (Number(sl.ch) || 0) + "% de chance de deixar um)" });
    }
    return r;
  }
  function previsaoSelo(m) {
    var sl = dados && dados.sl ? dados.sl : {}, nAf = lista(m.af).length, bx = Number(m.bx) || 0;
    var depois = Math.round(((1 + bx / 100) * (1 + (Number(sl.b) || 0) / 100) - 1) * 100);
    var ax = Number(sl.ax) || 1, dm = ((Number(sl.dm) || 150) / 100).toFixed(1).replace(".", ",");
    return "Corrida corrompida: gasta 1 Selo de Corrupção (você tem " + (Number(sl.n) || 0) + ")\n"
      + "Afixos  " + nAf + "  »  " + (nAf + ax) + "   (+" + ax + " da corrupção, sorteado)\n"
      + "Dano das criaturas  x1,0  »  x" + dm + "\n"
      + "Recompensa  +" + bx + "%  »  +" + depois + "%   (mais o afixo sorteado)\n"
      + "Concluir: +" + (Number(sl.htp) || 0) + " Hunting Task Points. Morrer ou sair: perde o selo.\n"
      + "O mapa não é alterado e não perde nível."
      + (m.cz ? "\n\n" + m.cz : "");
  }

  // abrir: sem revisita responde "Abrir" na principal; com revisita, encadeia a janela "Path of Valdraken"
  function abrirCorrida() {
    var i = confirmar, m = mapa(i);
    if (!m) { confirmar = -1; return; }
    // a linha do selo sem selo: fica na caixa (o texto ja diz o motivo)
    if (temSelo(m) && escolhaAbrir === linhaSelo(m) && m.cz !== "") return;
    confirmar = -1;
    if (lista(m.rv).length === 0 && !temSelo(m)) responder("Abrir", i);
    else iniciarCadeia({ tipo: "abrir", passo: "revisita", row: escolhaAbrir }, "Abrir", i);
  }

  // ---------------------------------------------------------------- janela
  property bool movido: false
  function centralizar() {
    if (!painel.parent || movido) return;
    painel.x = Math.max(0, Math.round((painel.parent.width - painel.width) / 2));
    painel.y = Math.max(0, Math.round((painel.parent.height - painel.height) / 2));
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto && raiz.visible
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar() }
    z: 10000
    caption: "Estátua do Cartógrafo"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 760
    height: 584
    focus: visible
    Keys.onEscapePressed: raiz.fecharSemAcao()

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }

    MouseArea {
      anchors { left: parent.left; right: parent.right; top: parent.top }
      height: painel.captionHeight
      drag.target: painel
      onPressed: raiz.movido = true
      drag.minimumX: 0; drag.minimumY: 0
      drag.maximumX: painel.parent ? painel.parent.width - painel.width : 0
      drag.maximumY: painel.parent ? painel.parent.height - painel.height : 0
    }

    Item {
      id: conteudo
      anchors.fill: parent
      anchors.leftMargin: painel.marginsToContent; anchors.rightMargin: painel.marginsToContent
      anchors.topMargin: painel.topMarginToContent; anchors.bottomMargin: painel.marginsToContent

      // ------------------------------------------------ corridas de hoje (slots)
      TibiaText {
        id: tituloSlots
        anchors { left: parent.left; top: parent.top }
        text: "Corridas de hoje"; color: raiz.cinza; font.bold: true
      }
      TibiaText {
        anchors { left: tituloSlots.right; leftMargin: 8; verticalCenter: tituloSlots.verticalCenter }
        text: raiz.livres() + " de " + raiz.porDia()
        color: raiz.livres() > 0 ? raiz.dourado : "#ff6a6a"; font.bold: true
      }

      Row {
        id: slots
        anchors { left: parent.left; top: tituloSlots.bottom; topMargin: 6 }
        spacing: 8
        z: 5                                  // a dica do slot passa por cima da caixa dos mapas
        Repeater {
          model: raiz.porDia()
          delegate: Item {
            id: slot
            required property int index
            property bool livre: index >= raiz.porDia() - raiz.livres()
            property bool alvo: arrasto.ativo && arrasto.slot === index
            width: 74; height: 74
            z: maSlot.containsMouse ? 1 : 0
            TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: slot.livre ? 0.8 : 0.35; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
            // corrida ja feita: fundo mais escuro
            Rectangle { anchors.fill: parent; anchors.margins: 2; visible: !slot.livre; color: "#80000000" }
            Rectangle {
              anchors.fill: parent; color: "transparent"
              border.width: slot.alvo ? 1 : 0
              border.color: slot.livre ? raiz.dourado : "#ff6a6a"
            }
            // corrida corrompida com selo (08/12/2026): slot roxo
            Rectangle {
              anchors.fill: parent; anchors.margins: 1
              visible: slot.u !== null && slot.u.tp === "selo"
              color: "#30c86bd8"; border.width: 1; border.color: raiz.roxo
            }
            // o mapa que gastou esta corrida (o servidor anota desde 02/12/2026)
            // as anotadas ficam nos ultimos slots usados (corridas de antes da anotacao ficam "Usada")
            property var u: {
              if (slot.livre || !raiz.dados || !raiz.dados.c || !raiz.dados.c.u) return null;
              var l = raiz.dados.c.u, usadas = raiz.porDia() - raiz.livres();
              return l[index - (usadas - l.length)] || null;
            }
            ScalableObjectDisplay {
              visible: slot.u !== null
              anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
              width: 32; height: 32
              showBackground: false; scaleFactor: 1; animated: true
              typeid: slot.u ? Number(slot.u.ic) || 0 : 0
            }
            TibiaText {
              anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
              text: slot.livre ? "Livre" : !slot.u ? "Usada"
                : ((slot.u.tp === "fenda" || slot.u.tp === "fendac") ? "Fenda" : slot.u.tp === "rush" ? "Rush" : ({ Medium: "Med.", Nemesis: "Nem." })[slot.u.nm] || slot.u.nm) + " " + (slot.u.p || slot.u.nv)   // 09/12/2026: "Nemesis 90" nao cabia
              color: slot.livre ? "#8fd16a" : !slot.u ? "#7a7a7a"
                : slot.u.res === "m" ? "#ff6a6a" : slot.u.res === "" ? raiz.dourado : "#a8a8a8"
            }
            MouseArea {
              id: maSlot; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton
            }
            // a dica do slot usado
            Rectangle {
              visible: maSlot.containsMouse && slot.u !== null
              z: 80
              anchors { top: parent.bottom; topMargin: 4; left: parent.left }
              width: dicaSlot.implicitWidth + 12; height: dicaSlot.implicitHeight + 8
              color: "#e0202020"; border.color: "#5a5a5a"
              TibiaText {
                id: dicaSlot
                anchors.centerIn: parent
                color: raiz.cinza
                text: !slot.u ? "" : slot.u.nm + " - nível " + slot.u.p + "\nCorrida de hoje: "
                  + (slot.u.res === "m" ? "morte" : slot.u.res === "" ? "em curso" : "feita") + "."
              }
            }
          }
        }
      }

      TibiaText {
        id: vagasTitulo
        anchors { left: slots.right; leftMargin: 12; top: slots.top }
        text: raiz.tituloVagas(); color: raiz.cinza; font.bold: true
      }
      TibiaText {
        anchors { left: vagasTitulo.left; right: parent.right; top: vagasTitulo.bottom; topMargin: 4 }
        text: raiz.textoVagas(); color: "#a8a8a8"; wrapMode: Text.WordWrap
      }

      // ------------------------------------------------ material (fixo)
      Rectangle {
        id: barraMaterial
        anchors { left: parent.left; right: parent.right; top: slots.bottom; topMargin: 6 }
        height: 38
        color: "#50000000"; border.color: "#38ffffff"
        z: 4
        Row {
          anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
          spacing: 2
          Repeater {
            id: repMaterial
            model: raiz.material()
            delegate: Item {
              id: mat
              required property var modelData
              // a barra tem largura fixa: com o bloco do selo (08/12/2026) cada um encolhe
              width: Math.min(118, Math.floor((barraMaterial.width - 12) / Math.max(1, repMaterial.count)) - 2); height: 34
              ScalableObjectDisplay {
                anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 32
                showBackground: false; scaleFactor: 1; animated: true
                typeid: Number(mat.modelData.ic) || 0
              }
              TibiaText {
                anchors { left: parent.left; leftMargin: 36; verticalCenter: parent.verticalCenter }
                text: mat.modelData.t || String(mat.modelData.q)
                color: Number(mat.modelData.q) > 0 ? raiz.dourado : "#7a7a7a"; font.bold: true
              }
              MouseArea { id: maMat; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
              Rectangle {
                visible: maMat.containsMouse
                z: 80
                anchors { top: parent.bottom; topMargin: 2; left: parent.left }
                width: dicaMat.implicitWidth + 12; height: dicaMat.implicitHeight + 8
                color: "#e0202020"; border.color: "#5a5a5a"
                TibiaText { id: dicaMat; anchors.centerIn: parent; color: raiz.cinza; text: mat.modelData.n + ": " + (mat.modelData.t || mat.modelData.q) }
              }
            }
          }
        }
      }

      // ------------------------------------------------ seus mapas (cartas)
      TibiaFrame2PixelUpFilledWithCaption {
        id: caixaMapas
        anchors { left: parent.left; top: barraMaterial.bottom; topMargin: 8; bottom: separador.top; bottomMargin: 8 }
        width: 330
        caption: "Seus mapas"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"

        // sem mapa na mochila (09/12/2026): quem dropa cada tipo de mapa, em tabela
        Column {
          visible: !!raiz.dados && raiz.dados.m.length === 0
          anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: caixaMapas.captionHeight + 8; leftMargin: 10; rightMargin: 10 }
          spacing: 8
          Column {
            width: parent.width
            spacing: 3
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter
              text: "Você não tem nenhum mapa"; color: raiz.dourado; font.bold: true
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              color: raiz.apagado
              text: "A Estátua só enxerga a sua mochila: mapas no depot ou na casa não aparecem."
            }
          }
          // fo = [{t, d, b=[{n, c}]}]
          Repeater {
            model: raiz.dados ? raiz.lista(raiz.dados.fo) : []
            delegate: Column {
              id: fonte
              required property var modelData
              required property int index
              // o modelData de um Repeater vira QVariantMap: a lista de dentro nao e Array; ler do JSON original
              property var bosses: raiz.dados && raiz.dados.fo && raiz.dados.fo[index] ? raiz.lista(raiz.dados.fo[index].b) : []
              width: parent ? parent.width : 0
              spacing: 4
              Item {
                width: parent.width; height: tituloFonte.implicitHeight + 4
                TibiaText { id: tituloFonte; anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 2 } text: fonte.modelData.t; color: raiz.dourado; font.bold: true }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#5a4a2a" }
              }
              TibiaText {
                width: parent.width; wrapMode: Text.WordWrap
                text: fonte.modelData.d; color: raiz.apagado
              }
              Grid {
                width: parent.width
                columns: 2; columnSpacing: 4; rowSpacing: 3
                Repeater {
                  model: fonte.bosses.length
                  delegate: Rectangle {
                    id: linhaBoss
                    required property int index
                    property var b: fonte.bosses[index]
                    width: fonte.bosses.length === 1 ? fonte.width : (fonte.width - 4) / 2
                    height: 20
                    color: "#262626"; border.color: "#3a3a3a"
                    TibiaText {
                      anchors { left: parent.left; leftMargin: 6; right: chanceBoss.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                      text: linhaBoss.b ? linhaBoss.b.n : ""; color: raiz.cinza; elide: Text.ElideRight
                    }
                    TibiaText {
                      id: chanceBoss
                      anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                      text: linhaBoss.b ? linhaBoss.b.c : ""; font.bold: true
                      color: linhaBoss.b && parseFloat(String(linhaBoss.b.c).replace(",", ".")) >= 50 ? "#8fd16a" : raiz.dourado
                    }
                  }
                }
              }
            }
          }
          TibiaText {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            color: raiz.apagado
            text: "Chance por jogador com 2% ou mais do dano no boss."
          }
        }

        TibiaScrollView {
          visible: !raiz.dados || raiz.dados.m.length > 0   // sem mapa: sem barra de rolagem por cima do aviso
          anchors.fill: parent
          anchors.topMargin: caixaMapas.captionHeight + 4
          anchors.leftMargin: 4; anchors.rightMargin: 2; anchors.bottomMargin: 4
          contentWidth: availableWidth
          Column {
            width: parent.width
            spacing: 3
            Repeater {
              model: raiz.dados ? raiz.dados.m.length : 0
              delegate: Item {
                id: carta
                required property int index
                property var m: raiz.mapa(index)
                property var tipo: m ? raiz.tipos[m.tp] : null
                width: parent ? parent.width : 0
                height: 44
                TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: raiz.sel === carta.index ? 0.95 : 0.45; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
                Rectangle { anchors.fill: parent; anchors.margins: 1; visible: raiz.sel === carta.index; color: "#302a2210"; border.color: "#8a6a2a" }
                // risco: comparado ao maior poder em que o personagem terminou vivo
                Rectangle {
                  x: 2; y: 4; width: 3; height: parent.height - 8
                  visible: raiz.risco(carta.m ? carta.m.rk : null) !== null
                  color: visible ? raiz.risco(carta.m.rk)[1] : "transparent"
                }
                ScalableObjectDisplay {
                  x: 6; anchors.verticalCenter: parent.verticalCenter
                  width: 32; height: 32
                  showBackground: false; scaleFactor: 1; animated: true
                  typeid: carta.m ? Number(carta.m.ic) : 0
                  opacity: carta.m && (carta.m.vg === "guardado" || carta.m.uh) ? 0.45 : 1
                }
                TibiaText {
                  id: ctag
                  anchors { right: parent.right; rightMargin: 7; top: parent.top; topMargin: 6 }
                  text: !carta.m ? "" : carta.m.uh ? "usado hoje" : carta.m.vg === "guardado" ? "guardado" : carta.tipo ? (carta.m.tp === "corrompido" ? carta.tipo[0] : "1 corrida") : carta.m.vg === "livre" ? "vaga livre" : ""
                  color: !carta.m ? raiz.apagado : carta.m.uh ? "#ff8a6a" : carta.m.vg === "guardado" ? raiz.apagado : carta.tipo ? carta.tipo[1] : "#8fd16a"
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 46; right: ctag.left; rightMargin: 4; top: parent.top; topMargin: 6 }
                  text: carta.m ? carta.m.nm : ""
                  color: raiz.dourado; font.bold: true; elide: Text.ElideRight
                }
                TibiaText {
                  id: cbonus
                  anchors { right: parent.right; rightMargin: 7; bottom: parent.bottom; bottomMargin: 6 }
                  text: carta.m && carta.m.bx > 0 ? "+" + carta.m.bx + "%" : ""
                  color: "#ffcf4a"
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 46; right: cbonus.left; rightMargin: 4; bottom: parent.bottom; bottomMargin: 6 }
                  text: carta.m ? "Nível " + carta.m.p + "  -  " + carta.m.af.length + (carta.m.af.length === 1 ? " afixo" : " afixos") : ""
                  color: raiz.motivoNaoAbre(carta.m).length && carta.m.vg !== "guardado" ? "#c87a6a" : "#a8a8a8"; elide: Text.ElideRight
                }

                // clicar = escolher; arrastar ate um slot livre = abrir (com confirmacao); duplo clique = abrir
                MouseArea {
                  anchors.fill: parent
                  property point inicio
                  onPressed: (e) => {
                    if (raiz.sel !== carta.index) {
                      if (raiz.modo === "escolher") raiz.modo = "ops";
                      else if (raiz.modo === "loja") raiz.modo = "afixos";
                    }
                    raiz.sel = carta.index; inicio = Qt.point(e.x, e.y)
                  }
                  onPositionChanged: (e) => {
                    if (!pressed) return;
                    if (!arrasto.ativo && (Math.abs(e.x - inicio.x) + Math.abs(e.y - inicio.y)) > 6
                        && raiz.motivoNaoAbre(carta.m).length === 0) {
                      arrasto.ativo = true; arrasto.icone = Number(carta.m.ic); arrasto.mapa = carta.index;
                    }
                    if (!arrasto.ativo) return;
                    var p = mapToItem(conteudo, e.x, e.y);
                    arrasto.x = p.x - 16; arrasto.y = p.y - 16;
                    arrasto.slot = arrasto.slotEm(p.x, p.y);
                  }
                  onReleased: (e) => {
                    if (!arrasto.ativo) return;
                    var s = arrasto.slot, livre = s >= raiz.porDia() - raiz.livres();
                    arrasto.ativo = false; arrasto.slot = -1;
                    if (s >= 0 && livre) raiz.pedirAbrir(carta.index);
                  }
                  onDoubleClicked: raiz.pedirAbrir(carta.index)
                }
              }
            }
          }
        }
      }

      // ------------------------------------------------ afixos do mapa escolhido
      TibiaFrame2PixelUpFilledWithCaption {
        id: caixaDetalhe
        anchors { left: caixaMapas.right; leftMargin: 8; right: parent.right; top: caixaMapas.top; bottom: caixaMapas.bottom }
        caption: raiz.modo === "loja" ? "Loja" : raiz.modo === "ops" ? "Operações"
          : raiz.modo === "escolher" && raiz.opSel ? raiz.opSel.r + ": escolha o afixo" : "Afixos"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        property var m: raiz.mapa(raiz.sel)
        property bool loja: raiz.modo === "loja"

        TibiaText {
          id: detNome
          anchors { left: parent.left; leftMargin: 8; right: parent.right; rightMargin: 8; top: parent.top; topMargin: caixaDetalhe.captionHeight + 6 }
          text: caixaDetalhe.loja ? "Loja da Estátua" : caixaDetalhe.m ? caixaDetalhe.m.nm : ""
          color: raiz.dourado; font.pixelSize: 14; font.bold: true
        }
        TibiaText {
          id: detInfo
          anchors { left: detNome.left; right: detNome.right; top: detNome.bottom; topMargin: 3 }
          color: caixaDetalhe.loja || !caixaDetalhe.m || !raiz.risco(caixaDetalhe.m.rk) ? "#a8a8a8" : raiz.risco(caixaDetalhe.m.rk)[1]
          text: {
            if (caixaDetalhe.loja) {
              var lj = raiz.dados && raiz.dados.lj ? raiz.dados.lj : { es: 0, ss: 0 };
              return "Essências: " + lj.es + "   Soulseals: " + lj.ss;
            }
            var m = caixaDetalhe.m;
            if (!m) return "";
            var t = "Nível " + m.p, tp = raiz.tipos[m.tp];
            if (tp) t += "  -  " + tp[0];
            if (m.tp === "corrompido") t += " (" + m.r + " corrida(s))";
            else if (m.tp !== "normal") t += " (1 corrida)";
            if (m.vg === "guardado") t += "  -  guardado";
            var rc = raiz.risco(m.rk);
            if (rc) t += "  -  " + rc[0];
            return t;
          }
        }
        TibiaText {
          id: detBonus
          anchors { left: detNome.left; right: detNome.right; top: detInfo.bottom; topMargin: 3 }
          color: "#ffcf4a"
          text: caixaDetalhe.loja ? "A essência sai da mochila primeiro, depois do stash."
            : !caixaDetalhe.m ? "" : caixaDetalhe.m.af.length === 0 ? "Sem afixos"
            : caixaDetalhe.m.af.length + (caixaDetalhe.m.af.length > 1 ? " afixos" : " afixo") + "  -  recompensa +" + caixaDetalhe.m.bx + "%"
        }

        TibiaScrollView {
          anchors { left: parent.left; leftMargin: 4; right: parent.right; rightMargin: 2; top: detBonus.bottom; topMargin: 8; bottom: parent.bottom; bottomMargin: 4 }
          contentWidth: availableWidth
          Column {
            width: parent.width
            spacing: 3
            // ---- operacoes
            Repeater {
              model: raiz.modo === "ops" ? raiz.opsVisiveis(caixaDetalhe.m) : []
              delegate: Item {
                id: linhaOp
                required property var modelData
                property var est: raiz.estadoOp(modelData)
                width: parent ? parent.width : 0
                height: 30
                TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: maOp.containsMouse ? 0.75 : 0.4; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
                TibiaText {
                  id: estOp
                  anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                  text: linhaOp.est[0]; color: linhaOp.est[1]
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 10; right: estOp.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                  text: linhaOp.modelData.r; font.bold: true; elide: Text.ElideRight
                  color: linhaOp.modelData.pg ? "#ff9c6b" : raiz.dourado
                }
                MouseArea { id: maOp; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.clicarOp(linhaOp.modelData) }
              }
            }
            // ---- loja
            Repeater {
              model: caixaDetalhe.loja && raiz.dados && raiz.dados.lj ? raiz.dados.lj.it : []
              delegate: Item {
                id: itLoja
                required property var modelData
                required property int index
                width: parent ? parent.width : 0
                height: 42
                TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: maLoja.containsMouse ? 0.75 : 0.4; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
                ScalableObjectDisplay {
                  x: 5; anchors.verticalCenter: parent.verticalCenter
                  width: 32; height: 32
                  showBackground: false; scaleFactor: 1; animated: true
                  typeid: Number(itLoja.modelData.ic) || 0
                }
                TibiaText {
                  id: precoLoja
                  anchors { right: parent.right; rightMargin: 7; top: parent.top; topMargin: 6 }
                  text: itLoja.modelData.p; font.bold: true
                  color: itLoja.modelData.ok ? "#ffcf4a" : "#ff6a6a"
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 45; right: precoLoja.left; rightMargin: 4; top: parent.top; topMargin: 6 }
                  text: itLoja.modelData.n; font.bold: true; color: raiz.dourado; elide: Text.ElideRight
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 45; right: parent.right; rightMargin: 6; bottom: parent.bottom; bottomMargin: 6 }
                  text: itLoja.modelData.ok ? "Clique para comprar 1." : "Você não tem o suficiente."
                  color: "#a8a8a8"; elide: Text.ElideRight
                }
                MouseArea { id: maLoja; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.confLoja = itLoja.index }
              }
            }
            // ---- afixos (no modo escolher, clicar escolhe o que sai)
            Repeater {
              model: (raiz.modo === "afixos" || raiz.modo === "escolher") && caixaDetalhe.m ? caixaDetalhe.m.af : []
              delegate: Item {
                id: afixo
                required property var modelData
                required property int index
                width: parent ? parent.width : 0
                height: 46
                TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: raiz.modo === "escolher" && maAf.containsMouse ? 0.8 : 0.4; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
                Rectangle { anchors.fill: parent; anchors.margins: 1; visible: raiz.modo === "escolher"; color: "transparent"; border.color: "#8a6a2a" }
                MouseArea {
                  id: maAf; anchors.fill: parent; hoverEnabled: true
                  enabled: raiz.modo === "escolher"
                  onClicked: { raiz.dicaIcone = ""; raiz.confOp = { op: raiz.opSel, af: afixo.modelData, ai: afixo.index } }
                }
                // arte propria do afixo (bin/valdraken/afixos/<chave>.png, 02/12/2026); sem arquivo, o sprite de item
                Image {
                  id: arteAf
                  x: 5; anchors.verticalCenter: parent.verticalCenter
                  width: 40; height: 40
                  smooth: true; mipmap: true
                  source: Qt.resolvedUrl("afixos/" + afixo.modelData.k + ".png")
                }
                ScalableObjectDisplay {
                  x: 9; anchors.verticalCenter: parent.verticalCenter
                  width: 32; height: 32
                  visible: arteAf.status !== Image.Ready
                  showBackground: false; scaleFactor: 1; animated: true
                  typeid: Number(afixo.modelData.ic) || 0
                }
                TibiaText {
                  id: abonus
                  anchors { right: parent.right; rightMargin: 7; top: parent.top; topMargin: 6 }
                  text: afixo.modelData.b > 0 ? "+" + afixo.modelData.b + "%" : ""
                  color: "#ffcf4a"; font.bold: true
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 53; right: abonus.left; rightMargin: 4; top: parent.top; topMargin: 7 }
                  text: afixo.modelData.n; font.bold: true; elide: Text.ElideRight
                  color: afixo.modelData.c === 1 ? "#c86bd8" : (raiz.corGrupo[afixo.modelData.g] || raiz.dourado)
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 53; right: parent.right; rightMargin: 6; bottom: parent.bottom; bottomMargin: 7 }
                  text: afixo.modelData.d; color: "#a8a8a8"; elide: Text.ElideRight
                }
              }
            }
          }
        }
      }

      // ------------------------------------------------ rodape
      TibiaHorizontalSeparator {
        id: separador
        anchors { left: parent.left; right: parent.right; bottom: bFechar.top; bottomMargin: 8 }
      }
      TibiaText {
        anchors { left: parent.left; right: bLoja.left; rightMargin: 8; verticalCenter: bFechar.verticalCenter }
        color: raiz.apagado; elide: Text.ElideRight
        text: {
          if (raiz.modo === "ops") return "Clique numa operação para ver o custo e confirmar.";
          if (raiz.modo === "escolher") return "Clique no afixo que vai sair.";
          if (raiz.modo === "loja") return "Clique num item para comprar.";
          var m = raiz.mapa(raiz.sel), mot = raiz.motivoNaoAbre(m);
          return mot.length && m ? mot : "Arraste um mapa até um slot livre para abrir a corrida.";
        }
      }
      TibiaButton {
        id: bFechar
        anchors { right: parent.right; bottom: parent.bottom }
        width: 70; text: "Fechar"
        onClicked: raiz.fecharSemAcao()
      }
      TibiaButton {
        id: bAbrir
        anchors { right: bFechar.left; rightMargin: 6; bottom: parent.bottom }
        width: 100; text: "Abrir corrida"
        enabled: raiz.motivoNaoAbre(raiz.mapa(raiz.sel)).length === 0
        onClicked: raiz.pedirAbrir(raiz.sel)
      }
      TibiaButton {
        id: bOps
        anchors { right: bAbrir.left; rightMargin: 6; bottom: parent.bottom }
        width: 90; text: raiz.modo === "ops" || raiz.modo === "escolher" ? "Afixos" : "Operações"
        enabled: raiz.mapa(raiz.sel) !== null
        onClicked: raiz.modo = (raiz.modo === "ops" || raiz.modo === "escolher") ? "afixos" : "ops"
      }
      TibiaButton {
        id: bLoja
        anchors { right: bOps.left; rightMargin: 6; bottom: parent.bottom }
        width: 70; text: raiz.modo === "loja" ? "Afixos" : "Loja"
        enabled: raiz.modo !== "loja" || (!!raiz.dados && raiz.dados.m.length > 0)
        onClicked: raiz.modo = raiz.modo === "loja" ? "afixos" : "loja"
      }

      // ------------------------------------------------ icone que segue o mouse no arrastar
      Item {
        id: arrasto
        property bool ativo: false
        property int icone: 0
        property int mapa: -1
        property int slot: -1
        visible: ativo
        width: 32; height: 32
        z: 50
        function slotEm(px, py) {
          for (var i = 0; i < slots.children.length; i++) {
            var s = slots.children[i];
            if (s.livre === undefined) continue;   // o Repeater tambem e filho da Row
            var p = s.mapToItem(conteudo, 0, 0);
            if (px >= p.x && px < p.x + s.width && py >= p.y && py < p.y + s.height) return s.index;
          }
          return -1;
        }
        ScalableObjectDisplay {
          anchors.fill: parent
          showBackground: false; scaleFactor: 1; animated: true
          typeid: arrasto.icone
        }
      }

      // ------------------------------------------------ confirmacao de abrir (com a escolha da categoria)
      Rectangle {
        anchors.fill: parent
        visible: raiz.confirmar >= 0
        color: "#a0000000"
        z: 60
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        // 09/12/2026: moldura de dialogo do Tibia (titulo na barra), como a Bigorna e o Craft
        TibiaDialogFrameWithCaption {
          id: caixaConfirma
          anchors.centerIn: parent
          caption: "Abrir corrida"
          source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
          width: 470 + 2 * marginsToContent; height: topMarginToContent + colAbrir.implicitHeight + 64 + marginsToContent
          property var m: raiz.mapa(raiz.confirmar)
          property var rv: caixaConfirma.m ? raiz.lista(caixaConfirma.m.rv) : []
          // a escolha atual: 0 = o proprio mapa
          property bool selo: raiz.temSelo(caixaConfirma.m)
          property bool naLinhaSelo: caixaConfirma.selo && raiz.escolhaAbrir === raiz.linhaSelo(caixaConfirma.m)
          property var rkSel: !caixaConfirma.m || caixaConfirma.naLinhaSelo ? null : raiz.escolhaAbrir === 0 ? caixaConfirma.m.rk
            : (caixaConfirma.rv[raiz.escolhaAbrir - 1] ? caixaConfirma.rv[raiz.escolhaAbrir - 1].rk : null)
          Column {
            id: colAbrir
            x: caixaConfirma.marginsToContent + 14; y: caixaConfirma.topMarginToContent + 10
            width: caixaConfirma.width - 2 * caixaConfirma.marginsToContent - 28
            spacing: 6
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter
              text: caixaConfirma.m ? caixaConfirma.m.nm + " - nível " + caixaConfirma.m.p : ""
              color: raiz.dourado; font.bold: true
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              visible: caixaConfirma.rkSel !== null && caixaConfirma.rkSel !== undefined
              text: visible ? caixaConfirma.rkSel.t : ""
              color: visible && raiz.risco(caixaConfirma.rkSel) ? raiz.risco(caixaConfirma.rkSel)[1] : "#a8a8a8"; font.bold: true
            }
            // Selo de Corrupcao (08/12/2026): antes » depois da corrida corrompida
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              visible: caixaConfirma.naLinhaSelo
              text: visible ? raiz.previsaoSelo(caixaConfirma.m) : ""
              color: caixaConfirma.m && caixaConfirma.m.cz ? "#ff6a6a" : raiz.roxo; font.bold: true
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              color: raiz.cinza
              text: {
                var m = caixaConfirma.m;
                if (!m) return "";
                var tp = raiz.tipos[m.tp];
                var t = "Abrir " + m.nm + " nível " + m.p + (tp && m.tp === "corrompido" ? " - " + tp[0] : "") + "?\n\n"
                  + "Gasta 1 das corridas de hoje (restam " + raiz.livres() + ").";
                if (m.tp === "fenda" || m.tp === "fendac" || m.tp === "rush") t += "\nEste mapa tem uma corrida só e some depois dela.";
                else if (m.vg === "livre") t += "\nO mapa vai ocupar uma vaga da categoria dele.";
                if (caixaConfirma.rv.length) t += "\n\nEscolha a categoria: o próprio mapa ou revisitar uma abaixo.";
                if (caixaConfirma.selo) t += "\nOu corrompa a corrida do próprio mapa com um Selo de Corrupção (última linha).";
                return t;
              }
            }
            Repeater {
              model: (caixaConfirma.rv.length || caixaConfirma.selo) ? caixaConfirma.rv.length + 1 + (caixaConfirma.selo ? 1 : 0) : 0
              delegate: Item {
                id: escolha
                required property int index
                property bool ehSelo: caixaConfirma.selo && index === caixaConfirma.rv.length + 1
                property var r: index === 0 || escolha.ehSelo ? caixaConfirma.m : caixaConfirma.rv[index - 1]
                property var rc: escolha.ehSelo ? (caixaConfirma.m && caixaConfirma.m.cz === ""
                    ? ["1 de " + (Number(raiz.dados.sl.n) || 0) + " selos", raiz.roxo] : ["sem selo", "#ff6a6a"])
                  : escolha.r ? raiz.risco(escolha.r.rk) : null
                width: parent ? parent.width : 0
                height: 30
                TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: raiz.escolhaAbrir === escolha.index ? 0.95 : (maEsc.containsMouse ? 0.7 : 0.4); source: "qrc:/images/2pixel-up-frame-borderimage.png" }
                Rectangle { anchors.fill: parent; anchors.margins: 1; visible: raiz.escolhaAbrir === escolha.index; color: "transparent"; border.color: "#8a6a2a" }
                TibiaText {
                  id: escRisco
                  anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                  text: escolha.rc ? escolha.rc[0] : ""; color: escolha.rc ? escolha.rc[1] : "#a8a8a8"
                }
                TibiaText {
                  anchors { left: parent.left; leftMargin: 10; right: escRisco.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                  font.bold: true; elide: Text.ElideRight
                  color: escolha.ehSelo ? raiz.roxo : raiz.dourado
                  text: !escolha.r ? "" : escolha.ehSelo ? "Corromper esta corrida  (nível " + escolha.r.p + ")"
                    : escolha.index === 0 ? escolha.r.nm + "  (nível " + escolha.r.p + ")"
                    : "Revisitar " + escolha.r.nm + "  (nível " + escolha.r.p + ")"
                }
                MouseArea { id: maEsc; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.escolhaAbrir = escolha.index }
              }
            }
          }
          Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.marginsToContent + 10 }
            spacing: 10
            TibiaButton {
              width: 80; text: "Abrir"
              onClicked: raiz.abrirCorrida()
            }
            TibiaButton {
              width: 80; text: "Cancelar"
              onClicked: raiz.confirmar = -1
            }
          }
        }
      }

      // ------------------------------------------------ confirmacao de operacao (padrao: antes » depois, custo em blocos, afixos possiveis)
      Rectangle {
        anchors.fill: parent
        visible: raiz.confOp !== null
        color: "#a0000000"
        z: 60
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        TibiaDialogFrameWithCaption {
          id: caixaOp
          anchors.centerIn: parent
          caption: caixaOp.op && caixaOp.m ? caixaOp.op.r + "  -  " + caixaOp.m.nm + " " + caixaOp.m.p : ""
          source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
          width: 600 + 2 * marginsToContent
          height: Math.min(conteudo.height - 10, topMarginToContent + colOp.implicitHeight + 64 + marginsToContent)
          property var op: raiz.confOp ? raiz.confOp.op : null
          property var af: raiz.confOp ? raiz.confOp.af : null
          property var m: raiz.mapa(raiz.sel)
          property var cc: caixaOp.op ? raiz.lista(caixaOp.op.cc) : []
          property var po: caixaOp.op ? raiz.lista(caixaOp.op.po) : []
          Column {
            id: colOp
            x: caixaOp.marginsToContent + 14; y: caixaOp.topMarginToContent + 10
            width: caixaOp.width - 2 * caixaOp.marginsToContent - 28
            spacing: 6
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              text: raiz.previsaoOp(caixaOp.op, caixaOp.af)
              visible: text.length > 0
              color: !caixaOp.op ? "#a8a8a8" : !caixaOp.op.ok ? "#a8a8a8" : caixaOp.op.pg ? "#ff9c6b" : "#8fd16a"; font.bold: true
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              text: raiz.corpoOp(caixaOp.op)
              visible: text.length > 0
              color: raiz.cinza
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter
              visible: caixaOp.cc.length > 0
              text: "Custo"; color: "#a8a8a8"
            }
            Flow {
              anchors.horizontalCenter: parent.horizontalCenter
              width: 2 * 280 + 6
              spacing: 6
              visible: caixaOp.cc.length > 0
              Repeater {
                model: caixaOp.cc
                delegate: Item {
                  id: bloco
                  required property var modelData
                  width: 280; height: 44
                  Rectangle {
                    anchors.fill: parent
                    color: "#70000000"
                    border.color: bloco.modelData.ok ? "#30ffffff" : "#a0ff6a6a"
                  }
                  ScalableObjectDisplay {
                    x: 5; anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32
                    showBackground: false; scaleFactor: 1; animated: true
                    typeid: Number(bloco.modelData.ic) || 0
                  }
                  TibiaText {
                    anchors { left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 4; top: parent.top; topMargin: 6 }
                    text: bloco.modelData.q + " " + bloco.modelData.n; color: raiz.dourado; elide: Text.ElideRight
                  }
                  TibiaText {
                    anchors { left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 4; bottom: parent.bottom; bottomMargin: 6 }
                    text: bloco.modelData.ok ? "tem " + bloco.modelData.t : "falta  -  tem " + bloco.modelData.t
                    color: bloco.modelData.ok ? "#8fd16a" : "#ff6a6a"; elide: Text.ElideRight
                  }
                }
              }
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              text: raiz.avisoOp(caixaOp.op)
              visible: text.length > 0
              color: "#ff8a6a"
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter
              visible: caixaOp.po.length > 0
              text: caixaOp.op && caixaOp.op.k === "trocar" ? "Pode entrar no lugar (passe o mouse):" : "Um destes pode entrar (passe o mouse):"
              color: "#a8a8a8"
            }
            Flow {
              anchors.horizontalCenter: parent.horizontalCenter
              width: 11 * 42 + 10 * 4
              spacing: 4
              visible: caixaOp.po.length > 0
              Repeater {
                model: caixaOp.po
                delegate: Item {
                  id: possivel
                  required property var modelData
                  width: 42; height: 42
                  Image {
                    id: artePo
                    anchors.centerIn: parent
                    width: 40; height: 40
                    smooth: true; mipmap: true
                    source: Qt.resolvedUrl("afixos/" + possivel.modelData.k + ".png")
                  }
                  ScalableObjectDisplay {
                    anchors.centerIn: parent
                    width: 32; height: 32
                    visible: artePo.status !== Image.Ready
                    showBackground: false; scaleFactor: 1; animated: true
                    typeid: Number(possivel.modelData.ic) || 0
                  }
                  MouseArea {
                    anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton
                    onContainsMouseChanged: raiz.dicaIcone = containsMouse ? raiz.dicaAfixo(possivel.modelData) : ""
                  }
                }
              }
            }
            TibiaText {
              width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
              visible: caixaOp.po.length > 0
              text: raiz.dicaIcone.length ? raiz.dicaIcone : " "
              color: raiz.dourado
            }
          }
          Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.marginsToContent + 10 }
            spacing: 10
            TibiaButton {
              width: 90; text: "Confirmar"
              visible: raiz.confOp !== null && raiz.confOp.op.ok
              onClicked: raiz.executarOp()
            }
            TibiaButton {
              width: 90; text: raiz.confOp !== null && raiz.confOp.op.ok ? "Cancelar" : "Voltar"
              onClicked: raiz.confOp = null
            }
          }
        }
      }

      // ------------------------------------------------ confirmacao de compra (fase 2)
      Rectangle {
        anchors.fill: parent
        visible: raiz.confLoja >= 0
        color: "#a0000000"
        z: 60
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        TibiaDialogFrameWithCaption {
          id: caixaLoja
          anchors.centerIn: parent
          caption: "Loja da Estátua"
          source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
          width: 380 + 2 * marginsToContent; height: topMarginToContent + textoLoja.implicitHeight + 70 + marginsToContent
          property var it: raiz.confLoja >= 0 && raiz.dados && raiz.dados.lj ? raiz.dados.lj.it[raiz.confLoja] : null
          TibiaText {
            id: textoLoja
            x: caixaLoja.marginsToContent + 14; y: caixaLoja.topMarginToContent + 12
            width: caixaLoja.width - 2 * caixaLoja.marginsToContent - 28
            wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
            color: raiz.cinza
            text: !caixaLoja.it ? "" : caixaLoja.it.ok ? "Comprar 1 " + caixaLoja.it.n + " por " + caixaLoja.it.p + "?"
              : caixaLoja.it.n + " custa " + caixaLoja.it.p + ".\nVocê não tem o suficiente."
          }
          Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.marginsToContent + 10 }
            spacing: 10
            TibiaButton {
              width: 80; text: "Comprar"
              visible: caixaLoja.it !== null && caixaLoja.it.ok
              onClicked: raiz.comprar()
            }
            TibiaButton {
              width: 80; text: caixaLoja.it !== null && caixaLoja.it.ok ? "Cancelar" : "Voltar"
              onClicked: raiz.confLoja = -1
            }
          }
        }
      }

      // ------------------------------------------------ esperando o servidor
      Rectangle {
        anchors.fill: parent
        visible: raiz.cadeia !== null
        color: "#80000000"
        z: 70
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        TibiaText {
          anchors.centerIn: parent
          text: "A estátua está trabalhando..."
          color: raiz.dourado; font.bold: true
        }
      }
    }
  }
}
