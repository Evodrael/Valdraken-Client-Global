import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Legendary Tier (aprimorar + transferir) em janela no client Global - 07/12/2026.
// Visual aprovado: "Forja de Exaltacao" (pecas do client 15.40; selo de tier AZUL para nao confundir com a Forja).
// Carregado por um Loader no PovTimer.qml (bin/valdraken/); imagens em bin/valdraken/legendary/.
//
// O servidor (legendary_modulo.lua) manda a ModalWindow "Legendary Tier" (linhas = it; botoes Aprimorar /
// Transferir / Fechar) e grava o JSON em valdraken_legendary logo antes. Este modulo vigia o dialogPlaceholder,
// pede <loginWebService>?legendary=<nome>, esconde a nativa e mostra a dele. A acao anda pela cadeia nativa,
// escondida, respondendo por ela:
//   Aprimorar : "Legendary Tier" [Aprimorar, linha] -> "Aprimorar Legendary Tier" [Confirmar] -> "Legendary Tier" com r
//   Transferir: "Legendary Tier" [Transferir, linha] -> "Transferir Legendary Tier" [Escolher, k]
//               -> "Transferir: confirmar" [Confirmar] -> "Legendary Tier" com r
// Fora do trilho (JSON que nao bate, sem resposta) a nativa volta, como no client sem o modulo.
//
// JSON v1: mesa og it=[{i,id,n,t,s,eq,cf,up={nt,c,rg,m,ok,x},d=[{j,id,tf,asc,gd,c,m,ok,x}]}] r={k,ok,fl,t,id,id2,c,nt}
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property string modo: "up"
  property int sel: -1
  property int alvo: -1
  property var nativo: null
  property var ctrl: null
  property Item placeholder: null
  property var jaVisto: null
  property string jaVistoTexto: ""
  property string passo: ""            // "" | "up" | "tr1" | "tr2" | "res"
  property int alvoK: -1
  property bool confirmando: false
  property var resultado: null
  property var pendente: null
  property var dadosPend: null       // resposta que chegou com a barra enchendo: a lista so troca no fim (17/12/2026)
  // 17/12/2026: tempos reduzidos (LT0 ao LT10 levava ~60 s so de espera)
  readonly property int tempoBarra: 600
  readonly property int mostraOk: 800
  readonly property int mostraFalha: 2000
  property bool ignorarR: false       // trocou de modo: o erro (r) do JSON antigo some do aviso
  readonly property var titulos: ["Legendary Tier", "Aprimorar Legendary Tier", "Transferir Legendary Tier", "Transferir: confirmar"]
  // cores do TibiaStyle
  readonly property color branco: "#f4f4f4"
  readonly property color cinzaCap: "#c0c0c0"
  readonly property color cinza: "#909090"
  readonly property color dourado: "#f7af48"
  readonly property color verde: "#44ad25"
  readonly property color vermelho: "#f75f5f"
  readonly property color laranja: "#ff9854"
  readonly property color azul: "#5fb4ff"

  function img(k) { return Qt.resolvedUrl("legendary/" + k + ".png") }
  function corChance(c) { return c >= 90 ? verde : (c >= 70 ? dourado : vermelho); }
  function regimeTxt(rg) { return rg === "bis" ? "Set 3750 (BIS): pode falhar." : (rg === "linha" ? "Linha Moonsilver / Stellar: pode falhar." : ""); }
  function cor(c, t) { return "<font color=\"" + c + "\">" + t + "</font>"; }

  // ---------------------------------------------------------------- endereco (conf/config.ini) e nome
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

  function lista(v) { return Array.isArray(v) ? v : []; }
  function itens() { return lista(dados ? dados.it : null); }
  function atual() { var it = itens(); return sel >= 0 && sel < it.length ? it[sel] : null; }
  function alvoAtual() { var e = atual(); var d = e ? lista(e.d) : []; return alvo >= 0 && alvo < d.length ? d[alvo] : null; }
  // indice na grade (0-based) -> indice em atual().d; -1 se nao recebe (j do JSON e 1-based)
  function alvoDe(i) {
    if (modo !== "tr") return -1;
    var d = atual() ? lista(atual().d) : [];
    for (var k = 0; k < d.length; k++) if (Number(d[k].j) - 1 === i) return k;
    return -1;
  }

  // ---------------------------------------------------------------- achar e vigiar as ModalWindows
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
    function onChildrenChanged() { raiz.ligarNativas(); vigia.restart() }
  }

  // 10/12/2026: a nativa some no MESMO quadro em que aparece (antes so a vigia, 40-240 ms depois: ela piscava).
  // Cada Item de janela do placeholder ganha uma ligacao no visibleChanged (o client reaproveita o Item).
  property var ligados: []
  function ligarNativas() {
    var novos = [];
    ligarEm(raiz.placeholder, 0, novos);
    for (var i = 0; i < novos.length; i++) novaNativa(novos[i]);
  }
  function ligarEm(item, fundo, novos) {
    if (!item || fundo > 4) return;
    if (item.controller !== undefined && item.controller !== null && ligados.indexOf(item) < 0) {
      var l = ligados.slice(); l.push(item); ligados = l;
      var este = item;
      este.visibleChanged.connect(function() { if (este.visible) raiz.novaNativa(este); });
      if (este.visible) novos.push(este);
    }
    var filhos = item.children || [];
    for (var j = 0; j < filhos.length; j++) ligarEm(filhos[j], fundo + 1, novos);
  }
  function novaNativa(item) {
    if (!item || item.visible === false) return;
    if (raiz.janela(item, 4) === null) return;
    if (raiz.recemFechada(item)) return;
    // as do meio da cadeia (Aprimorar, Transferir) so quando fomos nos que pedimos; sem pedido elas ficam (nativo)
    if (String(item.controller.dialogTitle) !== "Legendary Tier" && raiz.passo === "") return;
    item.opacity = 0; item.enabled = false;
    raiz.jaVisto = null;
    vigia.restart();
  }

  // o client REAPROVEITA o Item e o controller: a janela fechada so fica invisivel
  function janela(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && titulos.indexOf(String(c.dialogTitle)) >= 0 && typeof c.dialogText === "string")
      return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = janela(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  Timer {
    interval: 200; repeat: true
    running: raiz.placeholder !== null
    onTriggered: vigia.restart()
  }

  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      var item = raiz.janela(raiz.placeholder, 0);
      if (!item) {
        if (raiz.aberto && raiz.nativo && raiz.passo === "") { raiz.aberto = false; raiz.nativo = null; raiz.ctrl = null; }
        raiz.jaVisto = null; raiz.jaVistoTexto = "";
        return;
      }
      var c = item.controller;
      if (c === raiz.jaVisto && String(c.dialogText) === raiz.jaVistoTexto) return;
      raiz.jaVisto = c; raiz.jaVistoTexto = String(c.dialogText);
      raiz.chegou(item, String(c.dialogTitle));
    }
  }

  // 10/12/2026: fechado com resposta a caminho (trocou de aba no meio da acao): a janela que chega depois
  // e fechada em silencio, sem reabrir o modulo por cima do outro
  property bool descartar: false
  property var fechadoC: null
  property string fechadoTexto: ""
  property real fechadoAte: 0
  function novoPedido() { fechadoC = null; fechadoAte = 0; }
  function marcarFechado(c) { if (c) { fechadoC = c; fechadoTexto = String(c.dialogText); fechadoAte = Date.now() + 1500; } }
  function recemFechada(item) {
    var c = item ? item.controller : null;
    return !!c && c === fechadoC && Date.now() < fechadoAte && String(c.dialogText) === fechadoTexto;
  }
  function descartarJanela(item) {
    descartar = false;
    item.opacity = 0; item.enabled = false;
    var c = item.controller, b = temBotao(c, "Fechar");
    if (b >= 0) { try { c.answerButtonClicked(b, -1); } catch (e) {} }
    devolver(item);
  }

  function devolver(item) { if (item) { try { item.opacity = 1; item.enabled = true; } catch (e) {} } }

  function temBotao(c, rotulo) {
    var bs = c ? c.answerButtons : null;
    if (!bs) return -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === rotulo) return i;
    return -1;
  }

  // responde por uma janela da cadeia (escondida) e devolve o Item para a proxima
  function responder(item, rotulo, escolha) {
    var c = item.controller, b = temBotao(c, rotulo);
    if (b < 0) { soltar(item); return false; }
    try { c.answerButtonClicked(b, escolha); } catch (e) { soltar(item); return false; }
    devolver(item);
    return true;
  }

  function chegou(item, titulo) {
    if (titulo === "Legendary Tier") {
      if (recemFechada(item)) return;
      if (descartar) { passo = ""; espera.stop(); barra.parar(); descartarJanela(item); return; }
      carregar(item); return;
    }
    // janelas do meio da cadeia: so se fomos nos que pedimos
    var esperado = titulo === "Aprimorar Legendary Tier" ? "up" : (titulo === "Transferir Legendary Tier" ? "tr1" : "tr2");
    if (passo !== esperado) { if (passo !== "") soltar(item); return; }
    item.opacity = 0; item.enabled = false;
    if (passo === "up") { if (responder(item, "Confirmar", -1)) passo = "res"; }
    else if (passo === "tr1") {
      var e = atual(), n = item.controller.selectionList ? item.controller.selectionList.length : 0;
      if (!e || n !== lista(e.d).length) { soltar(item); return; }
      if (responder(item, "Escolher", alvoK)) passo = "tr2";
    } else if (responder(item, "Confirmar", -1)) passo = "res";
  }

  // ---------------------------------------------------------------- JSON
  function carregar(item) {
    var n = nome();
    if (base.length === 0 || n.length === 0) { soltar(item); return; }
    var c = item.controller;
    item.opacity = 0; item.enabled = false;           // esconde ja: evita piscar enquanto o JSON chega
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      var linhas = c.selectionList ? c.selectionList.length : 0;
      if (!d || d.v !== 1 || linhas !== raiz.lista(d.it).length) { raiz.soltar(item); return; }
      if (d.r && barra.rodando) raiz.dadosPend = d;   // senao a lista reordena e a animacao mostra outro item
      else { raiz.dados = d; raiz.dadosPend = null; }
      raiz.ctrl = c;
      raiz.ignorarR = false;
      raiz.nativo = item;
      var r = d.r || null;
      raiz.passo = "";
      espera.stop();
      if (r) {
        if (barra.rodando) raiz.pendente = r;
        else raiz.mostrarResultado(r);
      } else if (!barra.rodando) {
        raiz.escolher();
      }
      raiz.aberto = true;
    };
    x.open("GET", base + "?legendary=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  function soltar(item) {
    devolver(item);
    passo = ""; descartar = false; espera.stop(); confirmando = false; barra.parar(); voo.visible = false;
    aberto = false; nativo = null; ctrl = null;
  }

  function serve(e) { return modo === "up" ? !!e.up : (e.t > 0 && lista(e.d).length > 0); }

  function escolher() {
    var it = itens();
    if (sel >= 0 && sel < it.length && serve(it[sel])) {
      if (modo === "tr" && !(alvo >= 0 && alvo < lista(it[sel].d).length)) alvo = lista(it[sel].d).length > 0 ? 0 : -1;
      return;
    }
    sel = -1; alvo = -1;
    for (var i = 0; i < it.length; i++) if (serve(it[i]) && !it[i].eq) { sel = i; break; }
    if (sel < 0) for (var k = 0; k < it.length; k++) if (serve(it[k])) { sel = k; break; }
    if (sel >= 0 && modo === "tr") alvo = lista(it[sel].d).length > 0 ? 0 : -1;
  }

  function trocarModo(m) {
    if (barra.rodando || passo !== "" || modo === m) return;
    modo = m; alvo = -1; confirmando = false;
    ignorarR = true;
    resultado = null;
    escolher();
  }

  // clique na grade: na aba Transferir, um item marcado em azul vira o destino; senao vira o item escolhido
  function clicarCelula(i) {
    if (barra.rodando || passo !== "") return;
    var k = alvoDe(i);
    if (k >= 0) { alvo = k; }
    else {
      var it = itens();
      if (!it[i] || !serve(it[i])) return;
      sel = i;
      alvo = modo === "tr" && lista(it[i].d).length > 0 ? 0 : -1;
    }
    resultado = null; ignorarR = true;
  }

  function pode() {
    if (!dados || barra.rodando || passo !== "") return false;
    var e = atual();
    if (!e) return false;
    if (modo === "up") return !!e.up && e.up.ok === true;
    var x = alvoAtual();
    return !!x && x.ok === true;
  }

  function motivo() {
    if (!dados) return "";
    if (resultado !== null && !barra.rodando) return String(resultado.t || "");
    if (dados.r && !dados.r.ok && !ignorarR) return String(dados.r.t || "");
    var e = atual();
    if (!e) return "";
    if (modo === "up") return e.up ? String(e.up.x || "") : "";
    var x = alvoAtual();
    if (!x) return "";
    var m = String(x.x || "");
    return m === "" && !dados.mesa ? "Transferência só na mesa de Ahmun." : m;
  }

  // ---------------------------------------------------------------- acoes (pela nativa escondida)
  function fechar() {
    var c = ctrl, b = temBotao(c, "Fechar");
    marcarFechado(c);
    descartar = passo !== "";
    devolver(nativo);
    aberto = false; nativo = null; ctrl = null; confirmando = false;
    if (c && b >= 0) { try { c.answerButtonClicked(b, -1); } catch (e) {} }
  }

  function agir() {
    confirmando = false;
    var c = ctrl, e = atual();
    if (!c || !e || !pode()) return;
    var b = temBotao(c, modo === "up" ? "Aprimorar" : "Transferir");
    if (b < 0) return;
    var item = nativo;
    alvoK = alvo;
    nativo = null; ctrl = null; jaVisto = null; jaVistoTexto = "";
    passo = modo === "up" ? "up" : "tr1";
    resultado = null; pendente = null; dadosPend = null;
    barra.tocar();
    if (modo === "tr") voo.tocar();
    espera.restart();
    try { c.answerButtonClicked(b, sel); } catch (err) { soltar(item); return; }
    devolver(item);
  }

  Timer {
    id: espera
    interval: 9000
    onTriggered: if (raiz.passo !== "") raiz.soltar(null)
  }

  function mostrarResultado(r) {
    resultado = r;
    if (r.ok) {
      // volta a marcar o item pelo id (a lista muda de ordem)
      var quer = r.k === "tr" ? r.id2 : r.id, it = itens();
      for (var i = 0; i < it.length; i++) if (Number(it[i].id) === Number(quer) && (r.nt === undefined || Number(it[i].t) === Number(r.nt))) { sel = i; break; }
      if (r.k === "tr") modo = "up";
      alvo = -1;
    }
    escolher();
  }

  function custoTexto(m) {
    var p = [], l = lista(m);
    for (var i = 0; i < l.length; i++) p.push(l[i].q + " " + l[i].n);
    return p.join(" · ");
  }

  // ---------------------------------------------------------------- dica (balao ao passar o mouse)
  function dica(t, it) {
    if (!t || !it) { balao.visible = false; return; }
    var p = it.mapToItem(conteudo, it.width / 2, it.height);
    balao.texto = t;
    balao.x = Math.max(0, Math.min(conteudo.width - balao.width, p.x - balao.width / 2));
    balao.y = p.y + 4;
    balao.visible = true;
  }

  // ---------------------------------------------------------------- componentes (pecas do client)
  component Moldura: BorderImage {
    border { left: 2; top: 2; right: 2; bottom: 2 }
    horizontalTileMode: BorderImage.Repeat; verticalTileMode: BorderImage.Repeat
  }

  // caixa 2pixel com faixa de titulo e o "?" de ajuda
  component Caixa: Item {
    id: cx
    property string titulo: ""
    property bool escura: false
    property string ajuda: ""
    Moldura { anchors.fill: parent; source: raiz.img(cx.escura ? "frame-dark" : "frame") }
    BorderImage {
      x: 2; y: 2; width: parent.width - 4; height: 17
      source: raiz.img("header"); border { left: 2; right: 2; top: 0; bottom: 0 }
    }
    TibiaText { x: 0; y: 3; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: cx.titulo; color: raiz.cinzaCap; font.bold: true }
    Image {
      x: parent.width - 17; y: 5; width: 12; height: 12; source: raiz.img("icon-help"); visible: cx.ajuda !== ""
      MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: raiz.dica(cx.ajuda, parent); onExited: raiz.dica("", null) }
    }
  }

  // selo de tier: faixa azul 1..10 (16x11 cada)
  component Selo: Item {
    id: se
    property int t: 0
    width: 16; height: 11; clip: true
    visible: t >= 1 && t <= 10
    Image { x: -(se.t - 1) * 16; y: 0; source: raiz.img("lt"); smooth: false }
  }

  component Slot: BorderImage {
    id: sl
    property int ic: 0
    property int tam: 32
    property int t: 0
    source: raiz.img("slot")
    border { left: 3; top: 3; right: 3; bottom: 3 }
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: sl.tam; height: sl.tam
      showBackground: false; scaleFactor: sl.tam / 32; animated: true
      typeid: sl.ic
    }
    Selo { t: sl.t; anchors { right: parent.right; bottom: parent.bottom; rightMargin: sl.tam > 40 ? 2 : 1; bottomMargin: sl.tam > 40 ? 2 : 1 } }
  }

  // slot grande do palco (agora / depois)
  component Peca: Item {
    id: pc
    property string rot: ""
    property color corRot: raiz.cinza
    property int ic: 0
    property int t: 0
    property color brilho: "transparent"
    width: 86; height: 96
    Slot { id: grande; anchors.horizontalCenter: parent.horizontalCenter; width: 70; height: 70; tam: 64; ic: pc.ic; t: pc.t }
    Rectangle { anchors.fill: grande; color: "transparent"; border.width: 2; border.color: pc.brilho }
    TibiaText { anchors { top: grande.bottom; topMargin: 5; horizontalCenter: parent.horizontalCenter } text: pc.rot; color: pc.corRot; font.bold: true }
  }

  // linha dos requisitos: caixa funda e clara, nome, valor
  component Req: Item {
    id: rq
    required property var modelData
    readonly property bool ouro: String(modelData.n).toLowerCase() === "gold"
    readonly property int lado: raiz.reqCompacto ? 24 : 30   // 10/12/2026: com muitos requisitos as linhas ficam mais baixas
    readonly property int vw: raiz.reqCompacto ? 46 : 66
    width: 206; height: lado
    BorderImage {
      id: funda
      width: rq.lado; height: rq.lado
      source: raiz.img("funda"); border { left: 3; top: 3; right: 3; bottom: 3 }
      ScalableObjectDisplay {
        anchors.centerIn: parent; width: rq.lado - 4; height: rq.lado - 4
        showBackground: false; scaleFactor: (rq.lado - 4) / 32; animated: true
        visible: !rq.ouro; typeid: rq.ouro ? 0 : (Number(rq.modelData.ic) || 0)
      }
      Image { anchors.centerIn: parent; width: 18; height: 18; source: raiz.img("icon-goldcoin"); smooth: false; visible: rq.ouro }
    }
    TibiaText {
      x: rq.lado + 6; width: parent.width - x - rq.vw - 4; anchors.verticalCenter: parent.verticalCenter
      wrapMode: raiz.reqCompacto ? Text.NoWrap : Text.WordWrap; elide: Text.ElideRight; maximumLineCount: raiz.reqCompacto ? 1 : 2; text: rq.modelData.n; color: raiz.cinzaCap; font.bold: true
    }
    Valor { x: parent.width - rq.vw; width: rq.vw; anchors.verticalCenter: parent.verticalCenter; texto: rq.modelData.q; corTexto: rq.modelData.ok ? raiz.branco : raiz.vermelho }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: raiz.dica(rq.modelData.q + " " + rq.modelData.n + "  -  " + rq.modelData.t, rq); onExited: raiz.dica("", null) }
  }

  // caixa preta de valor (custo, saldo)
  component Valor: BorderImage {
    id: vl
    property string texto: ""
    property color corTexto: raiz.branco
    property bool moeda: false
    height: 20
    source: raiz.img("valor"); border { left: 2; top: 2; right: 2; bottom: 2 }
    Image { id: mo; visible: vl.moeda; width: 9; height: 9; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } source: raiz.img("icon-goldcoin") }
    TibiaText {
      anchors { right: vl.moeda ? mo.left : parent.right; rightMargin: vl.moeda ? 3 : 5; verticalCenter: parent.verticalCenter }
      text: vl.texto; color: vl.corTexto; font.bold: true
    }
  }

  // ---------------------------------------------------------------- janela (mesmas medidas do legendary.otui)
  property bool reqCompacto: false   // mais de 7 requisitos (linha Moonsilver/Stellar): linhas de 24 px
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    // sem Math.max: com scale < 1 o centro visual tem de bater com o centro da tela
    p.x = Math.round((p.parent.width - p.width) / 2);
    p.y = Math.round((p.parent.height - p.height) / 2);
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; if (raiz.confirmando) raiz.confirmando = false; else if (raiz.passo === "" && !barra.rodando) raiz.fechar() }
    z: 10000
    caption: "Legendary Tier"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 700 + 2 * marginsToContent
    height: topMarginToContent + 478 + marginsToContent
    // client pequeno: a janela encolhe para caber (centrada; o arrastar continua valendo)
    scale: parent ? Math.min(1, (parent.height - 8) / height, (parent.width - 8) / width) : 1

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
      x: painel.marginsToContent; y: painel.topMarginToContent
      width: 700; height: 478

      // ------------------------------------------------ abas (como na Forja oficial: icone a esquerda, ativa afundada)
      Row {
        x: 0; y: 0
        Repeater {
          model: [["up", "Aprimorar", "icon-fusion"], ["tr", "Transferir", "icon-transfer"]]
          delegate: TibiaButton {
            id: aba
            required property var modelData
            width: 350; height: 34
            checkable: false
            checked: raiz.modo === aba.modelData[0]
            text: aba.modelData[1]
            imageSource: raiz.img(aba.modelData[2])
            imageAnchor: "left"; imageXOffset: 8
            onClicked: raiz.trocarModo(aba.modelData[0])
          }
        }
      }

      // ------------------------------------------------ grade de itens (esquerda)
      Caixa {
        id: secItens
        x: 0; y: 39; width: 214; height: 400
        titulo: raiz.modo === "up" ? "Selecione o item" : "Quem doa e quem recebe"
        ajuda: "Itens com Legendary Tier no corpo e na mochila. O selo azul mostra o tier (1 a 10)."
        Flickable {
          id: flItens
          x: 9; y: 26; width: 196; height: 220
          clip: true
          contentHeight: grade.height
          boundsBehavior: Flickable.StopAtBounds
          Grid {
            id: grade
            columns: 4; spacing: 6
            Repeater {
              model: raiz.itens()
              delegate: Item {
                id: cel
                required property var modelData
                required property int index
                // o modelData converte as listas de dentro: ler do JSON original pelo indice
                readonly property var e: raiz.itens()[index]
                readonly property int k: raiz.alvoDe(index)
                readonly property bool ativo: !!e && (raiz.serve(e) || k >= 0)
                width: 38; height: 38
                opacity: ativo ? 1 : 0.4
                Slot { anchors.fill: parent; ic: Number(cel.modelData.id) || 0; t: Number(cel.modelData.t) || 0 }
                Image { x: 2; y: 2; width: 11; height: 12; source: raiz.img("icon-lock-red"); visible: !!cel.modelData.eq }
                Rectangle {
                  anchors.fill: parent; color: "transparent"; border.width: 2
                  border.color: raiz.sel === cel.index ? raiz.dourado : (cel.k >= 0 ? (cel.k === raiz.alvo ? raiz.azul : "#705fb4ff") : "transparent")
                }
                MouseArea {
                  anchors.fill: parent; hoverEnabled: true
                  onClicked: raiz.clicarCelula(cel.index)
                  onEntered: {
                    var t = cel.modelData.n + (Number(cel.modelData.t) > 0 ? "  -  LT " + cel.modelData.t : "") + (cel.modelData.eq ? "  (equipado)" : "");
                    if (cel.k >= 0) { var d = raiz.lista(raiz.atual().d)[cel.k]; t += "\nRecebe: LT " + d.tf + (d.asc ? "  (Ascensão)" : "") + (d.gd ? "  (guardar no cofre)" : ""); }
                    raiz.dica(t, cel);
                  }
                  onExited: raiz.dica("", null)
                }
              }
            }
          }
        }
        TibiaText {
          x: 14; y: 90; width: parent.width - 28
          horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          visible: !!raiz.dados && raiz.itens().length === 0
          text: "Nenhum item de Legendary Tier no corpo ou na mochila."
          color: raiz.cinza
        }
        Rectangle { x: 8; y: 256; width: parent.width - 16; height: 1; color: "#1c1c1c" }
        Rectangle { x: 8; y: 257; width: parent.width - 16; height: 1; color: "#707070" }
        TibiaText {
          x: 10; y: 264; width: parent.width - 20; elide: Text.ElideRight
          text: raiz.atual() ? raiz.atual().n : ""; color: raiz.branco; font.bold: true
        }
        TibiaText {
          x: 10; y: 279; width: parent.width - 20; elide: Text.ElideRight
          text: raiz.atual() ? raiz.atual().s + (Number(raiz.atual().t) > 0 ? "  -  LT " + raiz.atual().t : "") : ""; color: raiz.cinza
        }
        TibiaText {
          x: 10; y: 300; width: parent.width - 20; wrapMode: Text.WordWrap
          text: raiz.modo === "up" ? "Clique num item para ver o custo do próximo tier. Cadeado vermelho: equipado."
                                   : "1º clique: o item que doa o tier.\n2º clique: um item marcado em azul, que recebe."
          color: raiz.cinza
        }
      }

      // ------------------------------------------------ palco (direita): agora >> requisitos >> depois
      Caixa {
        id: palco
        x: 219; y: 39; width: 481; height: 400
        readonly property var e: raiz.atual()
        readonly property var up: e && e.up ? e.up : null
        readonly property var tx: raiz.modo === "tr" ? raiz.alvoAtual() : null
        readonly property bool maximo: raiz.modo === "up" && !!up && Number(up.nt) <= Number(e.t)
        readonly property var m: raiz.modo === "up" ? (up && !maximo ? raiz.lista(up.m) : []) : (tx ? raiz.lista(tx.m) : [])
        readonly property int chanceV: raiz.modo === "up" ? (up && !maximo ? Number(up.c) : -1) : (tx ? 100 : -1)
        Binding { target: raiz; property: "reqCompacto"; value: palco.m.length > 7 }
        titulo: raiz.modo === "up" ? "Aprimorar Legendary Tier" : "Transferir Legendary Tier"
        ajuda: "Aprimorar usa martelo, jewel, token e gold. Set 3750 e a linha Moonsilver/Stellar podem falhar."

        Caixa {
          id: req
          x: 130; y: 30; width: 220
          height: palco.m.length > 0 ? palco.m.length * (raiz.reqCompacto ? 27 : 34) - (raiz.reqCompacto ? 3 : 4) + 30 : 110
          escura: true
          titulo: "Requisitos"
          ajuda: "O material sai da mochila e, no que faltar, do stash. O gold sai do banco."
          Column {
            x: 7; y: 22; spacing: raiz.reqCompacto ? 3 : 4
            Repeater { model: palco.m; delegate: Req {} }
          }
          TibiaText {
            x: 8; y: 40; width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            visible: palco.m.length === 0 && (palco.maximo || (!!palco.tx && palco.tx.gd))
            text: palco.maximo ? "Este item já está no Legendary Tier máximo." : "Guardar no cofre é grátis."
            color: raiz.verde
          }
        }
        Image { x: req.x - 26; y: req.y + req.height / 2 - 12; width: 14; height: 25; source: raiz.img("icon-arrow-rightlarge") }
        Image { x: req.x + req.width + 12; y: req.y + req.height / 2 - 12; width: 14; height: 25; source: raiz.img("icon-arrow-rightlarge") }
        Peca {
          id: de
          x: req.x - 26 - 8 - 86; y: req.y + req.height / 2 - 35
          rot: !palco.e ? "" : (raiz.modo === "up" ? "agora" : "origem")
          corRot: raiz.modo === "up" ? raiz.cinza : raiz.laranja
          ic: palco.e ? Number(palco.e.id) : 0
          t: palco.e ? Number(palco.e.t) : 0
        }
        Peca {
          id: para
          x: req.x + req.width + 12 + 14 + 8; y: req.y + req.height / 2 - 35
          rot: !palco.e ? "" : (raiz.modo === "up" ? (palco.maximo ? "máximo" : "depois") : (palco.tx && palco.tx.gd ? "cofre" : "destino"))
          corRot: raiz.modo === "up" ? raiz.cinza : raiz.verde
          ic: !palco.e ? 0 : (raiz.modo === "up" ? Number(palco.e.id) : (palco.tx ? Number(palco.tx.id) : 0))
          t: !palco.e ? 0 : (raiz.modo === "up" ? (palco.maximo ? Number(palco.e.t) : (palco.up ? Number(palco.up.nt) : 0)) : (palco.tx ? Number(palco.tx.tf) : 0))
          brilho: raiz.resultado ? (raiz.resultado.ok ? "#8fff6a" : "#ff6a6a") : (barra.ocupada ? raiz.dourado : "transparent")
        }

        // chance + botao (a linha acompanha a altura dos requisitos)
        Item {
          id: acao
          x: (palco.width - 290) / 2; y: req.y + req.height + 14; width: 290; height: 38
          TibiaText {
            x: 0; y: 0; width: 150; horizontalAlignment: Text.AlignHCenter
            text: palco.chanceV < 0 ? "" : (raiz.modo === "up" ? (palco.chanceV < 100 ? "chance de sucesso" : "sem falha") : "chance")
            color: raiz.cinzaCap; font.bold: true
          }
          TibiaText {
            x: 0; y: 15; width: 150; horizontalAlignment: Text.AlignHCenter
            text: palco.chanceV >= 0 ? palco.chanceV + "%" : ""; color: raiz.corChance(palco.chanceV); font.bold: true; font.pixelSize: 14
          }
          TibiaButton {
            x: 290 - 126; y: 2; width: 126; height: 34
            visible: !barra.visible
            text: raiz.modo === "up" ? "Aprimorar" : "Transferir"
            imageSource: raiz.img("icon_3arrows"); imageAnchor: "left"; imageXOffset: 12
            enabled: raiz.pode()
            onClicked: raiz.confirmando = true
          }
          Valor {
            id: barra
            x: 0; y: 4; width: 290; height: 30
            property bool rodando: false
            // a barra enche antes de a resposta chegar: fica cheia ate o resultado, sem o botao piscar no meio
            readonly property bool ocupada: rodando || raiz.passo !== ""
            visible: ocupada || raiz.resultado !== null
            Rectangle {
              id: fill
              x: 2; y: 2; height: parent.height - 5
              width: 0
              color: barra.ocupada ? raiz.dourado : (raiz.resultado && raiz.resultado.ok ? "#3c9921" : "#a40f0f")
              NumberAnimation on width { id: enche; running: false; from: 0; to: barra.width - 5; duration: raiz.tempoBarra
                onStopped: { barra.rodando = false; if (raiz.dadosPend) { raiz.dados = raiz.dadosPend; raiz.dadosPend = null; } if (raiz.pendente) { var r = raiz.pendente; raiz.pendente = null; raiz.mostrarResultado(r); } } }
            }
            TibiaText {
              anchors.centerIn: parent; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
              font.bold: true
              color: barra.ocupada ? "#101010" : "#ffffff"
              text: barra.ocupada ? (raiz.modo === "up" ? (fill.width < barra.width / 2 ? "O martelo bate na jewel..." : "A jewel se funde ao item...")
                                                        : (fill.width < barra.width / 2 ? "O tier deixa a origem..." : "...e encontra o destino."))
                : (raiz.resultado ? (raiz.resultado.ok ? (raiz.resultado.nt !== undefined ? "Sucesso! Agora LT " + raiz.resultado.nt : "Sucesso!")
                                                       : (raiz.resultado.fl ? "Falhou. O material foi consumido." : "Não foi possível.")) : "")
            }
            function tocar() { fill.width = 0; rodando = true; enche.restart(); }
            function parar() { enche.stop(); rodando = false; }
          }
        }
        TibiaText {
          x: 14; y: acao.y + acao.height + 8; width: parent.width - 28
          horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
          readonly property bool arrisca: raiz.modo === "up" && !!palco.up && Number(palco.up.c) < 100
          text: !palco.e ? (raiz.modo === "up" ? "Nenhum item que aceite martelo." : "Nenhum item com Legendary Tier para doar.")
            : (raiz.modo === "up" ? (arrisca ? raiz.regimeTxt(palco.up.rg) + " Se falhar, o material é consumido e o item continua no LT " + palco.e.t + "."
                                              : "O martelo e a jewel saem da mochila e, no que faltar, do stash. O gold sai do banco.")
              : (!palco.tx ? "Escolha na grade um item marcado em azul para receber o tier."
                : (palco.tx.asc ? "Ascensão para Moonsilver: custa 3 níveis (LT " + palco.e.t + " vira LT " + palco.tx.tf + "). A origem fica sem tier."
                  : (palco.tx.gd ? "Guardar num item enferrujado é grátis. Para devolver, transfira do cofre para outro item do mesmo grupo."
                    : "O tier sai inteiro da origem e entra no destino (mesmo grupo: " + palco.e.s + ")."))))
          color: arrisca || (palco.tx && palco.tx.asc) ? raiz.laranja : raiz.cinza
        }
      }

      Timer {
        interval: raiz.resultado && raiz.resultado.ok ? raiz.mostraOk : raiz.mostraFalha; running: raiz.resultado !== null && !barra.rodando
        onTriggered: raiz.resultado = null
      }

      // item que voa da origem para o destino na transferencia
      ScalableObjectDisplay {
        id: voo
        property real f: 0
        visible: false
        z: 50
        width: 64; height: 64
        showBackground: false; scaleFactor: 2; animated: true
        typeid: palco.e ? Number(palco.e.id) : 0
        x: palco.x + de.x + 11 + (para.x - de.x) * f
        y: palco.y + de.y + 3 - Math.sin(f * Math.PI) * 40
        opacity: 0.9 - 0.5 * f
        NumberAnimation on f { id: vooAnim; running: false; from: 0; to: 1; duration: raiz.tempoBarra; onStopped: voo.visible = false }
        function tocar() { visible = true; vooAnim.restart(); }
      }

      // ------------------------------------------------ rodape: saldo, aviso, fechar
      Rectangle { x: 0; y: 447; width: 700; height: 1; color: "#1c1c1c" }
      Rectangle { x: 0; y: 448; width: 700; height: 1; color: "#707070" }
      Valor { x: 0; y: 456; width: 170; moeda: true; texto: raiz.dados ? String(raiz.dados.og) : "" }
      TibiaText {
        x: 180; y: 452; width: 700 - 180 - 96; height: 28
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        text: raiz.motivo()
        color: raiz.resultado !== null && raiz.resultado.ok && !barra.rodando ? raiz.verde : raiz.vermelho
      }
      TibiaButton {
        x: 700 - 86; y: 456; width: 86; height: 20
        text: "Fechar"
        enabled: raiz.passo === "" && !barra.rodando
        onClicked: raiz.fechar()
      }

      // balao de dica
      Rectangle {
        id: balao
        property string texto: ""
        visible: false
        z: 100
        width: Math.min(260, dicaTxt.implicitWidth + 12); height: dicaTxt.implicitHeight + 8
        color: "#e0101010"; border.width: 1; border.color: "#707070"
        TibiaText { id: dicaTxt; x: 6; y: 4; width: Math.min(248, implicitWidth); wrapMode: Text.WordWrap; text: balao.texto; color: raiz.cinzaCap }
      }
    }
  }

  // ---------------------------------------------------------------- confirmacao (TibiaDialog pequeno, igual ao LegConfirm do OTC)
  TibiaDialogFrameWithCaption {
    id: caixaConf
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.confirmando && painel.visible
    z: 10010
    readonly property var e: raiz.atual()
    readonly property var tx: raiz.modo === "tr" ? raiz.alvoAtual() : null
    readonly property string nomeDestino: tx && raiz.itens()[tx.j - 1] ? raiz.itens()[tx.j - 1].n : ""
    caption: raiz.modo === "up" ? "Confirmar aprimoramento" : (tx && tx.gd ? "Guardar no cofre" : "Confirmar transferência")
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 380 + 2 * marginsToContent
    scale: painel.scale
    height: topMarginToContent + colConf.height + marginsToContent
    x: painel.x + (painel.width - width) / 2
    y: painel.y + (painel.height - height) / 2
    focus: visible
    onVisibleChanged: if (visible) forceActiveFocus()
    // acao paga: Enter e Esc = Cancelar (confirmar exige clicar no botao)
    Keys.onReturnPressed: (e) => { e.accepted = true; raiz.confirmando = false }
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.confirmando = false }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    Column {
      id: colConf
      x: caixaConf.marginsToContent; y: caixaConf.topMarginToContent
      width: 380
      spacing: 8
      Item { width: 1; height: 2 }
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12
        Slot { width: 70; height: 70; tam: 64; ic: caixaConf.e ? Number(caixaConf.e.id) : 0; t: caixaConf.e ? Number(caixaConf.e.t) : 0 }
        Image { anchors.verticalCenter: parent.verticalCenter; width: 14; height: 25; source: raiz.img("icon-arrow-rightlarge") }
        Slot {
          width: 70; height: 70; tam: 64
          ic: !caixaConf.e ? 0 : (raiz.modo === "up" ? Number(caixaConf.e.id) : (caixaConf.tx ? Number(caixaConf.tx.id) : 0))
          t: !caixaConf.e ? 0 : (raiz.modo === "up" ? (caixaConf.e.up ? Number(caixaConf.e.up.nt) : 0) : (caixaConf.tx ? Number(caixaConf.tx.tf) : 0))
        }
      }
      TibiaText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; textFormat: Text.RichText
        color: raiz.branco; font.bold: true
        text: !caixaConf.e ? "" : (raiz.modo === "up"
          ? (caixaConf.e.up ? "Aprimorar " + raiz.cor(raiz.dourado, caixaConf.e.n) + " do " + raiz.cor(raiz.azul, "LT " + caixaConf.e.t) + " para o " + raiz.cor(raiz.azul, "LT " + caixaConf.e.up.nt)
              + (raiz.lista(caixaConf.e.up.m).length ? " por " + raiz.custoTexto(caixaConf.e.up.m) : "") + "?" : "")
          : (caixaConf.tx ? "Passar o " + raiz.cor(raiz.azul, "LT " + caixaConf.e.t) + " de " + raiz.cor(raiz.dourado, caixaConf.e.n) + " para " + raiz.cor(raiz.dourado, caixaConf.nomeDestino)
              + " (fica " + raiz.cor(raiz.azul, "LT " + caixaConf.tx.tf) + ")" + (raiz.lista(caixaConf.tx.m).length ? " por " + raiz.custoTexto(caixaConf.tx.m) : "") + "?" : ""))
      }
      Row {
        x: 0; width: parent.width; spacing: 6
        Image { y: 3; width: 10; height: 10; source: raiz.img("icon-inline-warning") }
        TibiaText {
          width: parent.width - 16; wrapMode: Text.WordWrap; textFormat: Text.RichText
          color: raiz.cinzaCap; font.bold: true
          readonly property int c: raiz.modo === "up" ? (caixaConf.e && caixaConf.e.up ? Number(caixaConf.e.up.c) : 100) : 100
          text: !caixaConf.e ? "" : (raiz.modo === "up"
            ? (c < 100 ? "Chance de sucesso: " + raiz.cor(raiz.corChance(c), c + "%") + ". Se falhar o material é consumido e o item continua no " + raiz.cor(raiz.azul, "LT " + caixaConf.e.t) + "."
                       : "Sem chance de falha. O material será consumido.")
            : ((caixaConf.tx && caixaConf.tx.asc ? "Ascensão: perde 3 níveis. " : "") + "Chance: 100%. A origem fica sem Legendary Tier" + (caixaConf.e.cf ? " e o cofre some." : ".")))
        }
      }
      Item {
        width: parent.width; height: 2
        Rectangle { width: parent.width; height: 1; color: "#1c1c1c" }
        Rectangle { y: 1; width: parent.width; height: 1; color: "#707070" }
      }
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        TibiaButton { width: 96; height: 20; text: raiz.modo === "up" ? "Aprimorar" : "Transferir"; onClicked: raiz.agir() }
        TibiaButton { width: 96; height: 20; text: "Cancelar"; onClicked: raiz.confirmando = false }
      }
      Item { width: 1; height: 2 }
    }
  }
}
