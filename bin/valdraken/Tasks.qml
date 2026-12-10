import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Tasks de kill em janela no client Global (10/12/2026, test server). Layout "A" (bancada) escolhido pelo Felipe,
// o mesmo do mod game_tasks do OTC. Carregado por um Loader no PovTimer.qml (bin/valdraken/).
// O servidor e quem decide (data-otservbr-global/scripts/custom/task_modulo.lua):
//   abrir   : "!task" (chat ou card da Central) manda a ModalWindow nativa "Task System" ("Choose a task group:",
//             botoes Next/Exit) e grava o JSON em valdraken_tasks. Este arquivo reconhece a nativa, le
//             <loginWebService>?tasks=<nome>, responde "Exit" e desenha. Sem JSON: a nativa fica (fallback).
//   leitura : {v=1, sq, a, ag, rv, rvt, lv, b=[{n,t,d,on}], f=[{k,n,t,at,fe,pr,di}], pk=[[{ic,t,n,x,b}]],
//              t=[{s,f,n,m,k,q,e(0 disp,1 ativa,2 feita,3 pronta),r,o={lt,lh,lb,ll,lf,la,ex}}], r={ok,t}}
//   escrita : pelo chatController.sendKeyword: "!task q abrir" | "!task q aceitar <s>" | "!task q cancelar <s>"
//             | "!task q entregar <s>" | "!task q todas <faixa>" (0 = todas). Depois le o JSON ate o "sq" subir.
// Sem busca por nome: campo de texto em QML solto nao recebe teclado no Global (a busca existe so no OTC).
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var chatCtl: null
  property var dados: null
  property int sq: 0
  property bool aberto: false
  property string aviso: ""
  property int faixaSel: 1
  property int sel: 0                // storage da task escolhida
  property var conf: null            // task em confirmacao de cancelamento
  property var placeholder: null
  property int esperaSq: 0           // sq que precisa vir depois de uma acao
  property int tentativas: 0
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color verm: "#ff6a6a"
  readonly property color laranja: "#ff9c6b"
  readonly property color cinza: "#c0c0c0"
  readonly property color cinzaEsc: "#a8a8a8"
  readonly property color branco: "#dfdfdf"

  onVisibleChanged: if (!visible) { aberto = false; conf = null }

  // ---------------------------------------------------------------- ligacao com o client e o servidor
  function nome() {
    var t = win ? win.title : "", i = t.lastIndexOf(" - ");
    return i < 0 ? "" : t.substring(i + 3);
  }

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

  function acharChat(item, fundo) {
    if (!item || fundo > 60) return null;
    if (item.objectName === "chat" && item.chatController) return item.chatController;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = acharChat(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  function comando(txt) {
    if (!chatCtl && win) chatCtl = acharChat(win.contentItem, 0);
    if (chatCtl && typeof chatCtl.sendKeyword === "function") {
      chatCtl.sendKeyword(txt);
      return true;
    }
    return false;
  }

  // depois(d) recebe o JSON valido (ou null)
  function ler(depois) {
    var n = nome();
    if (base.length === 0 || n.length === 0) { depois(null); return; }
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      if (d && (d.v !== 1 || !d.t || !d.f)) d = null;
      depois(d);
    };
    x.open("GET", base + "?tasks=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  function receber(d) {
    raiz.dados = d;
    raiz.sq = Number(d.sq) || 0;
    if (raiz.faixaSel > d.f.length) raiz.faixaSel = 1;
    if (!raiz.taskPor(raiz.sel)) raiz.sel = raiz.escolhaPadrao();
  }

  function carregar() {
    ler(function(d) {
      if (!d) { raiz.aviso = "Sem resposta do servidor. Use o !task no chat."; return; }
      if (raiz.esperaSq > 0 && (Number(d.sq) || 0) < raiz.esperaSq) {
        if (raiz.tentativas++ < 6) { recarga.restart(); return; }
        raiz.aviso = "O servidor não respondeu. Tente de novo.";
      }
      raiz.esperaSq = 0;
      raiz.aviso = "";
      raiz.receber(d);
    });
  }

  // manda "!task q ..." e espera o JSON novo (sq maior que o atual)
  function acao(txt) {
    conf = null;
    if (!comando(txt)) { aviso = "Mande no chat: " + txt; return; }
    aviso = "";
    esperaSq = sq + 1;
    tentativas = 0;
    recarga.restart();
  }

  Timer { id: recarga; interval: 600; onTriggered: raiz.carregar() }
  // atualiza o progresso enquanto a janela esta aberta (sem acao pendente)
  Timer {
    interval: 12000; repeat: true
    running: raiz.aberto && raiz.visible && raiz.conf === null
    onTriggered: if (raiz.esperaSq === 0) raiz.acao("!task q abrir")
  }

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

  // ---------------------------------------------------------------- a ModalWindow nativa do !task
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
  Timer {
    interval: 200; repeat: true
    running: raiz.placeholder !== null
    onTriggered: vigia.restart()
  }

  // so a janela PRINCIPAL do !task: titulo "Task System", texto "Choose a task group:", botoes Next/Exit
  function saidaDa(c) {
    var bs = c && c.answerButtons ? c.answerButtons : [];
    var tem = function(r) { for (var i = 0; i < bs.length; i++) if (String(bs[i]) === r) return i; return -1; };
    if (c.dialogTitle === "Task System" && String(c.dialogText || "").indexOf("Choose a task group") === 0
        && tem("Next") >= 0 && tem("Exit") >= 0) return tem("Exit");
    return -1;
  }

  function janelaTasks(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && item.opacity > 0 && saidaDa(c) >= 0) return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = janelaTasks(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  property var lidando: null
  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      if (raiz.lidando) return;
      var item = raiz.janelaTasks(raiz.placeholder, 0);
      if (!item) return;
      var c = item.controller;
      raiz.lidando = item;
      item.opacity = 0;
      item.enabled = false;
      raiz.ler(function(d) {
        var it = raiz.lidando;
        raiz.lidando = null;
        if (!d) { try { it.opacity = 1; it.enabled = true; } catch (e) {} return; }   // sem JSON: fica a nativa
        try { c.answerButtonClicked(raiz.saidaDa(c), -1); } catch (e) {}
        // o client reaproveita o Item: devolver, senao a proxima janela nasce invisivel
        try { it.opacity = 1; it.enabled = true; } catch (e) {}
        raiz.esperaSq = 0;
        raiz.receber(d);
        raiz.conf = null;
        raiz.aviso = "";
        raiz.aberto = true;
      });
    }
  }

  // ---------------------------------------------------------------- estado (tudo vem pronto do servidor)
  function milhar(n) {
    var s = String(Math.floor(Number(n) || 0));
    return s.replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  }
  function taskPor(s) {
    var l = dados && dados.t ? dados.t : [];
    for (var i = 0; i < l.length; i++) if (l[i].s === s) return l[i];
    return null;
  }
  function daFaixa() {
    var l = dados && dados.t ? dados.t : [], out = [];
    for (var i = 0; i < l.length; i++) if (l[i].f === faixaSel) out.push(l[i]);
    return out;
  }
  // a que esta mais perto de acabar (pronta primeiro), senao a primeira da faixa
  function escolhaPadrao() {
    var l = daFaixa(), melhor = -1, s = 0;
    for (var i = 0; i < l.length; i++) {
      var e = Number(l[i].e) || 0;
      var fr = e === 3 ? 2 : (e === 1 ? (Number(l[i].k) || 0) / Math.max(1, Number(l[i].q) || 1) : -0.5);
      if (fr > melhor) { melhor = fr; s = l[i].s; }
    }
    return s;
  }
  function faixa() { return dados && dados.f ? (dados.f[faixaSel - 1] || {}) : {} }
  function atual() { return taskPor(sel) }
  function premiosDe(t) { return t && dados && dados.pk ? (dados.pk[(Number(t.r) || 1) - 1] || []) : [] }
  function soma(campo) {
    var l = dados && dados.f ? dados.f : [], n = 0;
    for (var i = 0; i < l.length; i++) n += Number(l[i][campo]) || 0;
    return n;
  }
  function bonusLigados() {
    var l = dados && dados.b ? dados.b : [], out = [];
    for (var i = 0; i < l.length; i++) if (l[i].on) out.push((l[i].n || "") + " " + (l[i].t || ""));
    return out;
  }
  function bonusTodos() {
    var l = dados && dados.b ? dados.b : [], out = [];
    for (var i = 0; i < l.length; i++) out.push((l[i].on ? "[ativo] " : "[fora] ") + (l[i].n || "") + " " + (l[i].t || "") + ": " + (l[i].d || ""));
    return out.join("\n");
  }
  function texto(t) {
    var e = Number(t.e) || 0;
    if (e === 1) return milhar(t.k) + "/" + milhar(t.q);
    if (e === 2) return "feita hoje";
    if (e === 3) return "entregar!";
    return milhar(t.q) + " kills";
  }
  function cor(t) {
    var e = Number(t.e) || 0;
    return e === 1 ? dourado : ((e === 2 || e === 3) ? verde : "#8a8a8a");
  }
  function fracao(t) {
    var e = Number(t.e) || 0;
    if (e === 2 || e === 3) return 1;
    if (e === 1) return Math.max(0, Math.min(1, (Number(t.k) || 0) / Math.max(1, Number(t.q) || 1)));
    return 0;
  }
  function corBarra(t) {
    var e = Number(t.e) || 0;
    return e === 1 ? "#c8a040" : ((e === 2 || e === 3) ? "#4f9a2c" : "#555555");
  }

  // cor da roupa (indice 0..132 da paleta HSI do Tibia) -> "#rrggbb"
  function corRoupa(c) {
    c = Number(c) || 0;
    if (c >= 133) c = 0;
    var l1 = 0, l2 = 0, l3 = 0;
    if (c % 19 !== 0) {
      l1 = (c % 19) / 18.0;
      var g = Math.floor(c / 19);
      var t2 = [0.25, 0.25, 0.5, 0.667, 1, 1, 1], t3 = [1, 0.75, 0.75, 0.75, 1, 0.75, 0.5];
      l2 = t2[g]; l3 = t3[g];
    } else {
      l3 = 1 - Math.floor(c / 19) / 7;
    }
    var r = 0, gr = 0, b = 0;
    if (l3 === 0) return "#000000";
    if (l2 === 0) { r = gr = b = l3; }
    else if (l1 < 1 / 6) { r = l3; b = l3 * (1 - l2); gr = b + (l3 - b) * 6 * l1; }
    else if (l1 < 2 / 6) { gr = l3; b = l3 * (1 - l2); r = gr - (l3 - b) * (6 * l1 - 1); }
    else if (l1 < 3 / 6) { gr = l3; r = l3 * (1 - l2); b = r + (l3 - r) * (6 * l1 - 2); }
    else if (l1 < 4 / 6) { b = l3; r = l3 * (1 - l2); gr = b - (l3 - r) * (6 * l1 - 3); }
    else if (l1 < 5 / 6) { b = l3; gr = l3 * (1 - l2); r = gr + (l3 - gr) * (6 * l1 - 4); }
    else { r = l3; gr = l3 * (1 - l2); b = r - (l3 - gr) * (6 * l1 - 5); }
    var h = function(v) { var s = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16); return s.length < 2 ? "0" + s : s; };
    return "#" + h(r) + h(gr) + h(b);
  }

  // ---------------------------------------------------------------- componentes
  component Fundo: Rectangle {
    color: "#1b1b1b"
    border.width: 1
    border.color: "#080808"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#4c4c4c" }
    Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: "#4c4c4c" }
  }

  component Dica: TibiaText {
    property var r: null
    property Item alvo: null
    property bool ativo: false
    visible: ativo && text.length > 0
    parent: r && r.win ? r.win.contentItem : alvo
    z: 20000
    color: "#c0c0c0"
    width: Math.min(implicitWidth, 320)
    wrapMode: Text.WordWrap
    Rectangle { anchors.fill: parent; anchors.margins: -3; color: "#e0101010"; z: -1; border.color: "#606060" }
    x: {
      if (!visible || !alvo || !parent) return 0;
      var p = alvo.mapToItem(parent, 0, 0);
      var px = p.x + alvo.width + 8;
      if (px + width + 4 > parent.width) px = p.x - width - 8;
      return Math.max(4, px);
    }
    y: {
      if (!visible || !alvo || !parent) return 0;
      var p = alvo.mapToItem(parent, 0, 0);
      return Math.max(4, Math.min(p.y + 2, parent.height - height - 4));
    }
  }

  // bloco escuro do padrao (moldura 2px + fundo), borda dourada quando selecionado
  component Bloco: Item {
    id: bl
    property bool sel: false
    property bool hover: false
    property color fundo: "#70000000"
    property color borda: "transparent"
    TibiaFrame2PixelUpFilled { anchors.fill: parent; source: "qrc:/images/2pixel-up-frame-borderimage.png"; opacity: bl.hover ? 1 : 0.8 }
    Rectangle { anchors.fill: parent; anchors.margins: 2; color: bl.fundo }
    Rectangle {
      anchors.fill: parent; color: "transparent"; border.width: 1
      border.color: bl.sel ? "#d0f2d38a" : bl.borda
    }
  }

  // o monstro da task: outfit pelo lookType, ou item pelo lookTypeEx
  component Bicho: Item {
    property var o: null
    readonly property int lt: o ? (Number(o.lt) || 0) : 0
    readonly property int ex: o ? (Number(o.ex) || 0) : 0
    OutfitAppearanceInstanceRenderer {
      anchors.fill: parent
      visible: parent.lt > 0
      outfitId: visible ? parent.lt : 0
      showNoOutfitImage: false
      shrinkToFit: true
      headColor: raiz.corRoupa(parent.o ? parent.o.lh : 0)
      torsoColor: raiz.corRoupa(parent.o ? parent.o.lb : 0)
      legsColor: raiz.corRoupa(parent.o ? parent.o.ll : 0)
      detailColor: raiz.corRoupa(parent.o ? parent.o.lf : 0)
    }
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: 32; height: 32
      visible: parent.lt === 0 && parent.ex > 0
      showBackground: false; scaleFactor: 1; animated: true
      typeid: visible ? parent.ex : 0
    }
  }

  component Barra: Rectangle {
    property real fr: 0
    property color cor: "#c8a040"
    color: "#0c0c0c"
    Rectangle { x: 1; y: 1; height: parent.height - 2; width: Math.floor((parent.width - 2) * parent.fr); color: parent.cor }
  }

  // ---------------------------------------------------------------- janela
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.max(0, Math.round((p.parent.width - p.width) / 2));
    p.y = Math.max(0, Math.round((p.parent.height - p.height) / 2));
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto && raiz.visible
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; if (raiz.conf !== null) raiz.conf = null; else raiz.aberto = false }
    Keys.onReturnPressed: (e) => { e.accepted = true; if (raiz.conf !== null) raiz.conf = null }
    z: 10000
    caption: "Tasks de Kill"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 856 + 2 * marginsToContent
    height: topMarginToContent + 610 + marginsToContent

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
      width: 856; height: 610

      // ------------------------------------------------ resumo (topo)
      Row {
        id: resumo
        x: 0; y: 0
        spacing: 6
        Repeater {
          model: [
            { k: "Ativas", v: String(raiz.soma("at") + raiz.soma("pr")), c: raiz.dourado,
              d: raiz.soma("pr") > 0 ? raiz.soma("pr") + " pronta(s) para entregar" : "" },
            { k: "Feitas hoje", v: String(raiz.soma("fe")), c: raiz.verde, d: "" },
            { k: "Não aceitas", v: String(raiz.soma("di")), c: raiz.soma("di") > 0 ? raiz.laranja : raiz.cinzaEsc,
              d: raiz.soma("di") > 0 ? "Use \"Aceitar todas da faixa\" ou aceite uma por uma." : "" },
            { k: "Voltam às 17:55", v: "em " + (raiz.dados ? raiz.dados.rvt : "?"), c: raiz.dourado,
              d: "As tasks feitas hoje voltam na virada (17:55)." }
          ]
          delegate: Bloco {
            id: br
            required property var modelData
            width: 130; height: 40
            hover: maR.containsMouse
            TibiaText { anchors.horizontalCenter: parent.horizontalCenter; y: 4; text: br.modelData.k; color: raiz.cinzaEsc }
            TibiaText { anchors.horizontalCenter: parent.horizontalCenter; y: 19; text: br.modelData.v; color: br.modelData.c; font.bold: true; font.pixelSize: 13 }
            MouseArea { id: maR; anchors.fill: parent; hoverEnabled: true }
            Dica { r: raiz; alvo: br; ativo: maR.containsMouse; text: br.modelData.d }
          }
        }
        Bloco {
          id: bBonus
          width: 856 - 4 * 136; height: 40
          hover: maB.containsMouse
          TibiaText { anchors.horizontalCenter: parent.horizontalCenter; y: 4; text: "Bônus de kill e de prêmio"; color: raiz.cinzaEsc }
          TibiaText {
            anchors.horizontalCenter: parent.horizontalCenter; y: 19; width: parent.width - 10
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; font.bold: true; font.pixelSize: 13
            text: raiz.bonusLigados().length > 0 ? raiz.bonusLigados().join("  ·  ") : "nenhum agora"
            color: raiz.bonusLigados().length > 0 ? raiz.verde : raiz.cinzaEsc
          }
          MouseArea { id: maB; anchors.fill: parent; hoverEnabled: true }
          Dica { r: raiz; alvo: bBonus; ativo: maB.containsMouse; text: raiz.bonusTodos() }
        }
      }

      // ------------------------------------------------ faixas (esquerda)
      TibiaFrame2PixelUpFilledWithCaption {
        id: secFaixas
        x: 0; y: 48; width: 196; height: 526
        caption: "Faixas"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Column {
          id: colFaixas
          x: 5; y: secFaixas.captionHeight + 4
          width: parent.width - 10
          spacing: 3
          Repeater {
            model: raiz.dados && raiz.dados.f ? raiz.dados.f : []
            delegate: Bloco {
              id: bf
              required property var modelData
              required property int index
              readonly property bool atual: index + 1 === raiz.faixaSel
              readonly property int fe: Number(modelData.fe) || 0
              readonly property int at: Number(modelData.at) || 0
              readonly property int pr: Number(modelData.pr) || 0
              readonly property int di: Number(modelData.di) || 0
              width: colFaixas.width; height: 52
              sel: atual
              fundo: atual ? "#805a4a20" : "#70000000"
              hover: maF.containsMouse
              TibiaText { x: 8; y: 5; text: bf.modelData.n || ""; color: raiz.dourado; font.bold: true; font.pixelSize: 13 }
              TibiaText { x: parent.width - width - 8; y: 7; text: (bf.modelData.t || 0) + " tasks"; color: raiz.cinzaEsc }
              TibiaText {
                x: 8; y: 23; width: parent.width - 14; elide: Text.ElideRight
                text: bf.pr > 0 ? bf.pr + " para entregar  ·  " + bf.at + " ativas"
                  : (bf.fe > 0 ? bf.fe + (bf.fe === 1 ? " feita" : " feitas") + " hoje  ·  " + bf.at + " ativas"
                  : bf.at + " ativas" + (bf.di > 0 ? "  ·  " + bf.di + " não aceitas" : ""))
                color: (bf.pr > 0 || bf.fe > 0) ? raiz.verde : (bf.di > 0 ? raiz.laranja : raiz.cinzaEsc)
              }
              Barra { x: 8; y: parent.height - 10; width: parent.width - 16; height: 5; cor: "#5aaa46"; fr: bf.fe / Math.max(1, Number(bf.modelData.t) || 1) }
              MouseArea {
                id: maF; anchors.fill: parent; hoverEnabled: true
                onClicked: { raiz.faixaSel = bf.index + 1; raiz.sel = raiz.escolhaPadrao() }
              }
              Dica {
                r: raiz; alvo: bf; ativo: maF.containsMouse
                text: "Faixa " + (bf.modelData.n || "") + ": " + (bf.modelData.t || 0) + " tasks\n"
                  + (bf.at + bf.pr) + " ativas, " + bf.fe + " feitas hoje, " + bf.di + " não aceitas"
              }
            }
          }
        }
        TibiaText {
          x: 8; width: parent.width - 16; y: parent.height - height - 8
          wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
          color: raiz.cinzaEsc
          text: "Todas as tasks são diárias.\nNo login depois das 17:55 elas são aceitas sozinhas; ao completar, a recompensa cai sozinha (o gold vai para o banco)."
        }
      }

      // ------------------------------------------------ tasks da faixa (grade)
      TibiaFrame2PixelUpFilledWithCaption {
        id: secTasks
        x: 202; y: 48; width: 654; height: 246
        caption: "Tasks  -  faixa " + (raiz.faixa().n || "?") + " (" + raiz.daFaixa().length + ")"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Flickable {
          id: flTasks
          x: 7; y: secTasks.captionHeight + 4
          width: parent.width - 14; height: parent.height - y - 5
          clip: true
          contentHeight: flowTasks.height
          boundsBehavior: Flickable.StopAtBounds
          Flow {
            id: flowTasks
            width: flTasks.width
            spacing: 4
            Repeater {
              model: raiz.daFaixa()
              delegate: Bloco {
                id: bt
                required property var modelData
                readonly property int e: Number(modelData.e) || 0
                width: 124; height: 100
                sel: modelData.s === raiz.sel
                fundo: sel ? "#805a4a20" : ((e === 2 || e === 3) ? "#901d3a1a" : (e === 0 ? "#40000000" : "#70000000"))
                borda: (e === 2 || e === 3) ? "#804caf3a" : "transparent"
                hover: maT.containsMouse
                Bicho { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 44; height: 44; o: bt.modelData.o }
                TibiaText {
                  x: 3; y: 46; width: parent.width - 6; height: 26
                  horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                  text: bt.modelData.n || ""; color: raiz.branco
                }
                TibiaText {
                  anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 25
                  text: raiz.texto(bt.modelData); color: raiz.cor(bt.modelData); font.bold: true
                }
                Barra { x: 10; y: parent.height - 9; width: parent.width - 20; height: 4; fr: raiz.fracao(bt.modelData); cor: raiz.corBarra(bt.modelData) }
                MouseArea { id: maT; anchors.fill: parent; hoverEnabled: true; onClicked: raiz.sel = bt.modelData.s }
                Dica { r: raiz; alvo: bt; ativo: maT.containsMouse; text: (bt.modelData.n || "") + (bt.modelData.m ? "\nContam: " + bt.modelData.m : "") }
              }
            }
          }
        }
      }

      // ------------------------------------------------ detalhe da task escolhida
      TibiaFrame2PixelUpFilledWithCaption {
        id: secDet
        readonly property var t: raiz.atual()
        readonly property int e: t ? (Number(t.e) || 0) : -1
        x: 202; y: 300; width: 654; height: 274
        caption: t ? (t.n || "").toUpperCase() + "  -  DETALHE" : "DETALHE"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"

        Bicho { x: 10; y: secDet.captionHeight + 4; width: 56; height: 56; o: secDet.t ? secDet.t.o : null }
        TibiaText { x: 76; y: secDet.captionHeight + 8; text: secDet.t ? (secDet.t.n || "") : "Escolha uma task"; color: raiz.dourado; font.bold: true; font.pixelSize: 13 }
        TibiaText {
          x: parent.width - width - 14; y: secDet.captionHeight + 8; font.bold: true; font.pixelSize: 13
          text: !secDet.t ? "" : (secDet.e === 1 ? raiz.milhar(secDet.t.k) + " / " + raiz.milhar(secDet.t.q) + " kills"
            : (secDet.e === 2 ? "Feita hoje" : (secDet.e === 3 ? "Completa: entregue" : "Não aceita  ·  " + raiz.milhar(secDet.t.q) + " kills")))
          color: !secDet.t ? raiz.cinzaEsc : (secDet.e === 1 ? raiz.dourado : (secDet.e === 0 ? raiz.cinzaEsc : raiz.verde))
        }
        TibiaText {
          x: 76; y: secDet.captionHeight + 27; width: parent.width - 90; elide: Text.ElideRight
          color: raiz.cinzaEsc
          text: !secDet.t ? "" : ["Contam: " + (secDet.t.m || secDet.t.n || "")]
            .concat(secDet.e === 1 ? ["faltam " + raiz.milhar(Number(secDet.t.q) - Number(secDet.t.k))]
              : (secDet.e === 2 ? ["volta às 17:55 (em " + (raiz.dados ? raiz.dados.rvt : "?") + ")"] : []))
            .concat(["faixa " + (((raiz.dados && raiz.dados.f) ? raiz.dados.f[(Number(secDet.t.f) || 1) - 1] : null) || {}).n])
            .join("  ·  ")
        }
        Barra {
          x: 76; y: secDet.captionHeight + 45; width: parent.width - 90; height: 12
          fr: secDet.t ? raiz.fracao(secDet.t) : 0; cor: secDet.t ? raiz.corBarra(secDet.t) : "#555555"
        }
        TibiaText { x: 12; y: secDet.captionHeight + 68; text: "Recompensa"; color: raiz.cinza; font.bold: true }
        Flow {
          x: 10; y: secDet.captionHeight + 84; width: parent.width - 20
          spacing: 4
          Repeater {
            model: raiz.premiosDe(secDet.t)
            delegate: Bloco {
              id: bp
              required property var modelData
              width: 208; height: 44
              Fundo {
                x: 4; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36
                ScalableObjectDisplay {
                  anchors.centerIn: parent; width: 32; height: 32
                  showBackground: false; scaleFactor: 1; animated: true
                  typeid: Number(bp.modelData.ic) || 0
                }
              }
              TibiaText { x: 46; y: 7; width: parent.width - 50; elide: Text.ElideRight; text: (bp.modelData.t || "") + " " + (bp.modelData.n || ""); color: raiz.dourado; font.bold: true }
              TibiaText { x: 46; y: 24; width: parent.width - 50; elide: Text.ElideRight; text: bp.modelData.x ? bp.modelData.x : "na mochila"; color: bp.modelData.b ? raiz.verde : raiz.cinzaEsc }
            }
          }
        }
        TibiaText {
          anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 56
          width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
          text: raiz.aviso.length > 0 ? raiz.aviso : (raiz.dados && raiz.dados.r ? (raiz.dados.r.t || "") : "")
          color: raiz.aviso.length > 0 ? raiz.verm : (raiz.dados && raiz.dados.r && raiz.dados.r.ok ? raiz.verde : raiz.verm)
        }
        TibiaButton {
          x: 12; y: parent.height - height - 10
          width: 130; height: 28
          enabled: !!secDet.t && secDet.e !== 2 && raiz.esperaSq === 0
          text: secDet.e === 0 ? "Aceitar" : (secDet.e === 1 ? "Cancelar task" : (secDet.e === 3 ? "Entregar" : "Feita hoje"))
          onClicked: {
            var t = secDet.t;
            if (!t) return;
            if (secDet.e === 0) raiz.acao("!task q aceitar " + t.s);
            else if (secDet.e === 1) raiz.conf = t;
            else if (secDet.e === 3) raiz.acao("!task q entregar " + t.s);
          }
        }
        TibiaButton {
          readonly property int di: Number(raiz.faixa().di) || 0
          x: parent.width - width - 12; y: parent.height - height - 10
          width: 190; height: 28
          enabled: di > 0 && raiz.esperaSq === 0
          text: di > 0 ? "Aceitar todas da faixa (" + di + ")" : "Aceitar todas da faixa"
          onClicked: raiz.acao("!task q todas " + raiz.faixaSel)
        }
      }

      // ------------------------------------------------ rodape
      TibiaText {
        x: 4; y: 586
        text: raiz.dados ? "Level " + raiz.milhar(raiz.dados.lv) + "  ·  atualiza sozinha a cada 12 s" : ""
        color: raiz.cinzaEsc
      }
      TibiaButton {
        x: 856 - 64 - 6 - 90; y: 582; width: 90; height: 24
        text: "Atualizar"
        enabled: raiz.esperaSq === 0
        onClicked: raiz.acao("!task q abrir")
      }
      TibiaButton {
        x: 856 - 64; y: 582; width: 64; height: 24
        text: "Fechar"
        onClicked: { raiz.aberto = false; raiz.conf = null }
      }

      // ------------------------------------------------ confirmacao de cancelamento (Enter e Esc = Voltar)
      Rectangle {
        anchors.fill: parent
        visible: raiz.conf !== null
        color: "#a0000000"
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }
        TibiaFrame2PixelUpFilledWithCaption {
          anchors.centerIn: parent
          width: 360; height: 170
          caption: "Cancelar task"
          source: "qrc:/images/2pixel-up-frame-borderimage.png"
          Rectangle { anchors.fill: parent; anchors.margins: 2; anchors.topMargin: 20; color: "#e0202020" }
          TibiaText {
            anchors.horizontalCenter: parent.horizontalCenter; y: 30
            text: raiz.conf ? (raiz.conf.n || "") + "  " + raiz.milhar(raiz.conf.k) + "/" + raiz.milhar(raiz.conf.q) : ""
            color: raiz.laranja; font.bold: true; font.pixelSize: 13
          }
          TibiaText {
            x: 14; y: 56; width: parent.width - 28
            wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
            text: raiz.conf ? "Cancelar zera o progresso: você perde " + raiz.milhar(raiz.conf.k) + " kills.\nA task fica disponível para aceitar de novo." : ""
            color: "#ff8a6a"
          }
          TibiaButton {
            x: parent.width - 90 - 12 - 8 - 120; y: parent.height - height - 12; width: 120; height: 24
            text: "Cancelar task"
            onClicked: { var t = raiz.conf; raiz.conf = null; if (t) raiz.acao("!task q cancelar " + t.s) }
          }
          TibiaButton {
            x: parent.width - 90 - 12; y: parent.height - height - 12; width: 90; height: 24
            text: "Voltar"
            onClicked: raiz.conf = null
          }
        }
      }
    }
  }
}
