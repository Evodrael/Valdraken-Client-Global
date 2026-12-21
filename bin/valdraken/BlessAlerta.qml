import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Alerta de sem bless no client Global (20/12/2026), o mesmo desenho do game_blessalerta do OTC.
// Carregado por um Loader no PovTimer.qml.
//
// O servidor (bless_alerta.lua) manda a ModalWindow "Sem blessings" de 10 em 10 min para quem esta desprotegido.
// Este modulo esconde a nativa e responde "Fechar" nela NA HORA (assim ela nao prende as hotkeys de quem esta
// cacando), le os numeros do texto e mostra a janela dele, que tambem nao pega o teclado.
// "Comprar" vai pelo chat escondido: "!central q bless comprar". Ao entrar: "!central q bless ola" (o servidor
// so manda o aviso em combate para quem tem este modulo).
//
// Contrato com o texto da nativa (ver modal() no servidor), paragrafos separados por linha em branco:
//   [0] "... sem blessings (N de T)."   [1] "... mochila M% ... equipado E%."
//   [2] "Comprar as que faltam: CS (voce tem: DS)."   [3] opcional: porque a compra falhou
// Texto fora desse formato: a nativa fica (sai da frente).
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property var placeholder: null
  property bool aberto: false
  property var d: null                  // { n, t, m, e, cs, ds, r }
  property var chatCtl: null
  readonly property string titulo: "Sem blessings"
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color laranja: "#ff9c6b"
  readonly property color cinza: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"

  function img(k) { return Qt.resolvedUrl("blessalerta/" + k + ".png") }

  // ---------------------------------------------------------------- nome e chat escondido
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
    if (!chatCtl || typeof chatCtl.sendKeyword !== "function") return false;
    chatCtl.sendKeyword(txt);
    return true;
  }

  // entrou no jogo: se apresenta (6 s e 20 s depois, fora do "ola" da Central: ela aceita 1 pedido a cada 300 ms)
  property string logado: ""
  property int olaPasso: 0
  Timer {
    interval: 1000; repeat: true; running: true
    onTriggered: {
      var n = raiz.nome();
      if (n !== raiz.logado) {
        raiz.logado = n;
        raiz.aberto = false; raiz.d = null; raiz.olaPasso = 0;
        if (n.length > 0) ola.restart(); else ola.stop();
      }
    }
  }
  Timer {
    id: ola
    interval: raiz.olaPasso === 0 ? 6000 : 14000
    onTriggered: {
      if (raiz.nome().length === 0) return;
      raiz.comando("!central q bless ola");
      raiz.olaPasso++;
      if (raiz.olaPasso < 2) ola.restart();
    }
  }

  // ---------------------------------------------------------------- achar e vigiar a ModalWindow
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
  // a nativa some no mesmo quadro em que aparece (o client reaproveita o Item: liga no visibleChanged)
  property var ligados: []
  function ligarNativas() {
    var novos = [];
    ligarEm(raiz.placeholder, 0, novos);
    for (var i = 0; i < novos.length; i++) tratar(novos[i]);
  }
  function ligarEm(item, fundo, novos) {
    if (!item || fundo > 4) return;
    if (item.controller !== undefined && item.controller !== null && ligados.indexOf(item) < 0) {
      var l = ligados.slice(); l.push(item); ligados = l;
      var este = item;
      este.visibleChanged.connect(function() { if (este.visible) raiz.tratar(este); });
      if (este.visible) novos.push(este);
    }
    var filhos = item.children || [];
    for (var j = 0; j < filhos.length; j++) ligarEm(filhos[j], fundo + 1, novos);
  }
  function janela(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && c.dialogTitle === raiz.titulo && typeof c.dialogText === "string")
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
      if (item) raiz.tratar(item);
    }
  }

  function temBotao(c, rotulo) {
    var bs = c ? c.answerButtons : null;
    if (!bs) return -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === rotulo) return i;
    return -1;
  }

  function ler(texto) {
    var p = String(texto).split(/\n\s*\n/);
    if (p.length < 3) return null;
    var a = p[0].match(/\((\d+) de (\d+)\)/);
    var b = p[1].match(/mochila (\d+)%/);
    var e = p[1].match(/equipado ([\d.,]+)%/);
    var c = p[2].match(/faltam:\s*(.+?)\s*\(voc\S* tem:\s*(.+?)\)/);
    if (!a || !b || !e || !c) return null;
    return { n: Number(a[1]), t: Number(a[2]), m: Number(b[1]), e: e[1], cs: c[1], ds: c[2], r: p.length > 3 ? p.slice(3).join(" ").trim() : "" };
  }

  // a nativa do alerta: le, responde "Fechar" (o servidor nao faz nada nele) e mostra a daqui
  function tratar(item) {
    if (!item || item.visible === false) return;
    var c = item.controller;
    if (!c || c.dialogTitle !== raiz.titulo) return;
    var dados = ler(c.dialogText);
    var b = temBotao(c, "Fechar");
    if (!dados || b < 0) { item.opacity = 1; item.enabled = true; return; }   // fora do trilho: a nativa fica
    item.opacity = 0; item.enabled = false;
    try { c.answerButtonClicked(b, -1); } catch (x) { item.opacity = 1; item.enabled = true; return; }
    item.opacity = 1; item.enabled = true;                                   // o Item volta visivel para a proxima
    raiz.d = dados;
    raiz.esperando = false;
    if (!raiz.aberto) raiz.movido = false;
    raiz.aberto = true;
  }

  property bool esperando: false
  function comprar() {
    if (esperando) return;
    if (!comando("!central q bless comprar")) return;
    esperando = true;
    fimEspera.restart();
  }
  // comprou: o servidor nao manda nada de volta para ca (so a mensagem verde); falhou: manda a nativa de novo
  Timer {
    id: fimEspera
    interval: 1500
    onTriggered: { if (raiz.esperando) { raiz.esperando = false; raiz.aberto = false; } }
  }

  // ---------------------------------------------------------------- peças
  component Moldura: BorderImage {
    border { left: 2; top: 2; right: 2; bottom: 2 }
    horizontalTileMode: BorderImage.Repeat; verticalTileMode: BorderImage.Repeat
  }
  component Bloco: Item { Moldura { anchors.fill: parent; source: raiz.img("frame-dark") } }
  component Meio: TibiaText { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: raiz.branco }
  component Cinza: BorderImage {
    id: bt
    property bool ativo: true
    property string texto: ""
    property color cor: raiz.cinzaCap
    property color corInativo: "#727272"
    signal clicado()
    source: raiz.img(ma.pressed ? "button-grey-down" : "button-grey-up")
    border { left: 1; top: 1; right: 1; bottom: 1 }
    TibiaText {
      anchors.centerIn: parent; anchors.horizontalCenterOffset: ma.pressed ? 1 : 0; anchors.verticalCenterOffset: ma.pressed ? 1 : 0
      text: bt.texto; font.bold: true; color: bt.ativo ? bt.cor : bt.corInativo
    }
    MouseArea { id: ma; anchors.fill: parent; enabled: bt.ativo; onClicked: bt.clicado() }
  }
  component Chance: Bloco {
    id: ch
    property string valor: ""
    property string rotulo: ""
    property color cor: raiz.vermelho
    width: 172; height: 46
    Meio { y: 6; text: ch.valor; color: ch.cor; font.bold: true; font.pixelSize: 13 }
    Meio { y: 25; text: ch.rotulo; color: raiz.cinza }
  }

  property bool movido: false

  // ---------------------------------------------------------------- janela (nao pega o teclado)
  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto && raiz.d !== null
    onVisibleChanged: if (visible && !raiz.movido && parent) {
      x = Math.round((parent.width - width) / 2);
      y = Math.round(parent.height * 0.18);
    }
    z: 10000
    caption: "Atenção"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 350 + 2 * marginsToContent
    height: topMarginToContent + 300 + marginsToContent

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
      width: 350; height: 300
      readonly property var d: raiz.d ? raiz.d : ({ n: 0, t: 7, m: 0, e: "0", cs: "", ds: "", r: "" })

      Image { x: (350 - 56) / 2; y: 0; width: 56; height: 56; source: raiz.img("alerta"); smooth: true; mipmap: true }
      Meio {
        y: 62; font.bold: true; font.pixelSize: 13; color: raiz.vermelho
        text: conteudo.d.n === 0 ? "Você está SEM blessings" : "Você está com poucas blessings"
      }
      Meio { y: 81; text: "Blessings de proteção: " + conteudo.d.n + " de " + conteudo.d.t }

      Chance { x: 0; y: 104; valor: conteudo.d.m + "%"; rotulo: "a mochila inteira"; cor: conteudo.d.m >= 50 ? raiz.vermelho : raiz.laranja }
      Chance { x: 178; y: 104; valor: conteudo.d.e + "%"; rotulo: "cada item equipado"; cor: raiz.laranja }
      Meio { y: 154; text: "chance de cair se você morrer agora"; color: raiz.cinza }

      Bloco {
        x: 65; y: 176; width: 220; height: 42
        ScalableObjectDisplay {
          x: 6; y: 5; width: 32; height: 32
          showBackground: false; scaleFactor: 1; animated: true; typeid: 3043; cumulativeCount: 100
        }
        TibiaText { x: 42; y: 6; width: 172; horizontalAlignment: Text.AlignHCenter; text: "Custo: " + conteudo.d.cs; color: raiz.dourado; font.bold: true }
        TibiaText { x: 42; y: 22; width: 172; horizontalAlignment: Text.AlignHCenter; text: "você tem " + conteudo.d.ds; color: raiz.verde }
      }

      TibiaText {
        x: 0; y: 224; width: 350; height: 40
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        text: raiz.esperando ? "Aguarde..." : conteudo.d.r
        color: raiz.esperando ? raiz.dourado : raiz.vermelho
      }

      Cinza {
        x: 0; y: 274; width: 190; height: 26
        texto: "Comprar blessings"; cor: raiz.dourado
        ativo: !raiz.esperando
        onClicado: raiz.comprar()
      }
      Cinza { x: 230; y: 274; width: 120; height: 26; texto: "Fechar"; onClicado: raiz.aberto = false }
    }
  }
}
