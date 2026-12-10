import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Raids em janela no client Global - 06/12/2026.
// Carregado por um Loader no PovTimer.qml (bin/valdraken/).
//
// O servidor (raid_modulo.lua) grava o JSON em valdraken_raids logo antes de mandar uma destas ModalWindows:
//   * "Teleporte de Raid" (Raid Teleport Scroll): uma linha por raid, na ordem de r; botoes Select/Close.
//     Viajar = answerButtonClicked("Select", linha da raid).
//   * a da estatua (titulo = tt: "Covil de Kroazur", "Raid do Vulcongra"...): linhas = e (mundo aberto /
//     instancia de cada boss); botoes Entrar/Fechar. Entrar = answerButtonClicked("Entrar", linha de e).
// Este modulo pede <loginWebService>?raids=<nome>, esconde a nativa e mostra a dele.
// Sem resposta (ou numero de linhas diferente) a nativa fica, como no client sem o modulo.
//
// JSON v1: o sc aid ag sel tt r=[{k,n,lv,ok,tr,ch,chn,cq,dn,dp,fx,b=[{n,st,t,o,pub,ins,lo=[{i,c,q}]}]}] e=[{r,b,t,l}]
//          x=[{r,b,t,l,aid,n}] (08/12/2026: entrar de longe; no scroll a linha de x[i] e r.length + i)
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property int sel: 0                  // raid mostrada (0-based)
  property var nativo: null
  property var ctrl: null
  property Item placeholder: null
  property var jaVisto: null
  property string jaVistoTitulo: ""
  property real recebidoEm: 0          // Date.now() quando o JSON chegou
  property real agora: Date.now()      // relogio da contagem regressiva
  readonly property string tituloScroll: "Teleporte de Raid"
  readonly property var titulosEstatua: ["Covil de Kroazur", "Covil de Gorzindel", "Covil de Tarbaz", "Esferas Elementais",
    "Covil de Razzagorn", "Covil de Tyrn", "Covil de Terofar", "Raid do Vulcongra", "Biblioteca Perdida"]
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color cinza: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"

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

  // ---------------------------------------------------------------- achar e vigiar a ModalWindow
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
    if (!(raiz.janela(item, 4) !== null)) return;
    item.opacity = 0; item.enabled = false;
    raiz.jaVisto = null;
    vigia.restart();
  }

  function ehNossa(c) {
    if (!c || typeof c.dialogTitle !== "string") return false;
    return c.dialogTitle === tituloScroll || titulosEstatua.indexOf(c.dialogTitle) >= 0;
  }

  // o client REAPROVEITA o Item e o controller: a janela fechada so fica invisivel
  function janela(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && item.visible !== false && ehNossa(c)) return item;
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
        if (raiz.aberto && raiz.nativo) { raiz.aberto = false; raiz.nativo = null; raiz.ctrl = null; }
        raiz.jaVisto = null; raiz.jaVistoTitulo = "";
        return;
      }
      var c = item.controller;
      if (c === raiz.jaVisto && String(c.dialogTitle) === raiz.jaVistoTitulo) return;
      raiz.jaVisto = c; raiz.jaVistoTitulo = String(c.dialogTitle);
      raiz.carregar(item);
    }
  }

  // contagem regressiva do vivo/morto
  Timer {
    interval: 1000; repeat: true
    running: raiz.aberto
    onTriggered: raiz.agora = Date.now()
  }

  // ---------------------------------------------------------------- JSON
  function devolver(item) { if (item) { try { item.opacity = 1; item.enabled = true; } catch (e) {} } }

  function soltar(item) {
    devolver(item);
    aberto = false; nativo = null; ctrl = null;
  }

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
      var titulo = String(c.dialogTitle);
      var ok = !!d && d.v === 1;
      if (ok && titulo === raiz.tituloScroll) ok = d.o === "scroll" && linhas === raiz.lista(d.r).length + raiz.lista(d.x).length;
      else if (ok) ok = d.o === "estatua" && d.tt === titulo && linhas === raiz.lista(d.e).length;
      if (!ok) { soltar(item); return; }
      raiz.dados = d;
      raiz.ctrl = c;
      raiz.nativo = item;
      raiz.recebidoEm = Date.now();
      raiz.agora = Date.now();
      raiz.sel = Math.max(0, (Number(d.sel) || 1) - 1);
      raiz.aberto = true;
    };
    x.open("GET", base + "?raids=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  // ---------------------------------------------------------------- respostas pela nativa
  function temBotao(c, rotulo) {
    var bs = c ? c.answerButtons : null;
    if (!bs) return -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === rotulo) return i;
    return -1;
  }

  function responder(rotulo, linha) {
    var c = ctrl, b = temBotao(c, rotulo), item = nativo;
    aberto = false; nativo = null; ctrl = null;
    if (c && b >= 0) { try { c.answerButtonClicked(b, linha); } catch (e) {} }
    devolver(item);                                    // a nativa ja fechou; o Item volta visivel para a proxima
  }

  function fechar() {
    if (dados && dados.o === "scroll") responder("Close", -1);
    else responder("Fechar", -1);
  }

  function viajar() {
    if (!dados || dados.o !== "scroll") return;
    var r = raid();
    if (!r || !r.ok || !dados.sc) return;
    responder("Select", sel);
  }

  // 08/12/2026: entrar de qualquer lugar. Na estatua: linhas de e (botao Entrar). Pelo scroll: linhas de x,
  // que vem na ModalWindow do scroll depois das raids (linha = r.length + i, botao Select). O servidor exige
  // o scroll, o nivel/acesso da raid e estar fora de combate.
  function listaEntradas() {
    if (!dados) return [];
    return dados.o === "scroll" ? lista(dados.x) : lista(dados.e);
  }

  function indiceEntrada(bi, tipo) {
    var e = listaEntradas();
    for (var i = 0; i < e.length; i++)
      if (Number(e[i].r) === sel + 1 && Number(e[i].b) === bi + 1 && e[i].t === tipo) return i;
    return -1;
  }

  function entrar(bi, tipo) {
    var i = indiceEntrada(bi, tipo);
    if (i < 0) return;
    if (dados.o === "scroll") {
      var r = raid();
      if (!r || !r.ok || !dados.sc) return;
      responder("Select", lista(dados.r).length + i);
    } else {
      responder("Entrar", i);
    }
  }

  function linhaEntrada(bi, tipo) {
    var i = indiceEntrada(bi, tipo);
    return i < 0 ? null : listaEntradas()[i];
  }

  function podeEntrar() {
    if (!dados) return false;
    if (dados.o !== "scroll") return true;
    var r = raid();
    return !!dados.sc && !!r && !!r.ok;
  }

  // ---------------------------------------------------------------- textos
  function raid() { var r = lista(dados ? dados.r : null); return sel >= 0 && sel < r.length ? r[sel] : null; }

  function mmss(seg) {
    seg = Math.max(0, Math.floor(seg));
    var h = Math.floor(seg / 3600), m = Math.floor((seg % 3600) / 60), s = seg % 60;
    if (h > 0) return h + "h" + (m < 10 ? "0" : "") + m;
    return m + ":" + (s < 10 ? "0" : "") + s;
  }

  // [texto, cor, vivo]
  function estado(b) {
    var resta = (Number(b.t) || 0) - (agora - recebidoEm) / 1000;
    if (b.st === "vivo") return resta <= 0 ? ["Vivo - saindo do covil", dourado, true] : ["Vivo - some em " + mmss(resta), verde, true];
    if (b.st === "alavanca") return ["Boss de alavanca - chame quando quiser", dourado, false];
    return resta <= 0 ? ["Renascendo agora", dourado, false] : ["Morto - renasce em " + mmss(resta), cinza, false];
  }

  function estadoRaid(r) {
    var bs = lista(r.b), vivos = 0, melhor = null;
    for (var i = 0; i < bs.length; i++) {
      var e = estado(bs[i]);
      if (e[2]) vivos++;
      if (!melhor || e[2]) melhor = e;
    }
    if (bs.length > 1 && vivos > 0) return [vivos + " de " + bs.length + " bosses vivos", verde];
    return melhor ? melhor : ["", cinza];
  }

  function textoInfo(r) {
    var p = [];
    if (Number(r.lv) > 0) p.push("Nível " + r.lv + "+");
    if (r.chn) p.push("Chave: " + r.chn + " (você tem " + (Number(r.cq) || 0) + ")");
    if (r.fx) p.push("Faixa " + r.fx);
    return p.join("  -  ");
  }

  function textoDominio(r) {
    if (r.dn) return ["Guild dona da semana: " + r.dn + (r.dp ? "  -  " + r.dp : ""), verde];
    if (r.dp) return ["Sem guild dona esta semana  -  " + r.dp, dourado];
    if (r.k === "magma") return ["Fora da disputa de domínio das guilds", cinza];
    return ["Sem guild dona esta semana - nenhuma bandeira fincada", cinza];
  }

  // ---------------------------------------------------------------- componentes (visual do OTC)
  component Fundo: Rectangle {
    color: "#1b1b1b"
    border.width: 1
    border.color: "#080808"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: "#4c4c4c" }
    Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: "#4c4c4c" }
  }

  component Bloco: Item {
    id: bl
    property bool sel: false
    property color borda: "transparent"
    TibiaFrame2PixelUpFilled { anchors.fill: parent; source: "qrc:/images/2pixel-up-frame-borderimage.png"; opacity: 0.8 }
    Rectangle { anchors.fill: parent; anchors.margins: 2; color: bl.sel ? "#903a2f14" : "#70000000" }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: bl.sel ? "#f2d38a" : bl.borda }
  }

  component Slot: Fundo {
    property int ic: 0
    property int tam: 32
    width: 36; height: 36
    ScalableObjectDisplay {
      anchors.centerIn: parent
      width: parent.tam; height: parent.tam
      showBackground: false; scaleFactor: parent.tam / 32; animated: true
      typeid: parent.ic
    }
  }

  // ---------------------------------------------------------------- janela (mesmas medidas do raids.otui)
  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.max(0, Math.round((p.parent.width - p.width) / 2));
    p.y = Math.max(0, Math.round((p.parent.height - p.height) / 2));
  }

  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.fechar() }
    z: 10000
    caption: "Raids"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 700 + 2 * marginsToContent
    height: topMarginToContent + 486 + marginsToContent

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
      width: 700; height: 486

      // ------------------------------------------------ lista das raids
      TibiaFrame2PixelUpFilledWithCaption {
        id: secLista
        x: 0; y: 0; width: 210; height: parent.height - 34
        caption: "RAIDS"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"
        Flickable {
          id: flLista
          x: 5; y: secLista.captionHeight + 4
          width: parent.width - 10; height: parent.height - y - 5
          clip: true
          contentHeight: colLista.height
          boundsBehavior: Flickable.StopAtBounds
          Column {
            id: colLista
            width: flLista.width
            spacing: 3
            Repeater {
              model: raiz.dados ? raiz.lista(raiz.dados.r) : []
              delegate: Bloco {
                id: linhaRaid
                required property var modelData
                required property int index
                readonly property var est: raiz.agora >= 0 ? raiz.estadoRaid(modelData) : ["", raiz.cinza]
                width: colLista.width; height: 40
                sel: raiz.sel === index
                Rectangle { x: 8; y: 9; width: 8; height: 8; color: linhaRaid.est[1] }
                TibiaText {
                  x: 22; y: 4; width: parent.width - 74; elide: Text.ElideRight
                  text: linhaRaid.modelData.n; color: raiz.branco; font.bold: true
                }
                TibiaText {
                  anchors { right: parent.right; rightMargin: 7 } y: 5
                  text: Number(linhaRaid.modelData.lv) > 0 ? linhaRaid.modelData.lv + "+" : ""
                  color: linhaRaid.modelData.ok ? raiz.cinza : raiz.vermelho
                }
                TibiaText {
                  x: 22; y: parent.height - 19; width: parent.width - 29; elide: Text.ElideRight
                  text: linhaRaid.est[0]; color: linhaRaid.est[1]
                }
                MouseArea { anchors.fill: parent; onClicked: raiz.sel = linhaRaid.index }
              }
            }
          }
        }
      }

      // ------------------------------------------------ cabecalho da raid escolhida
      Bloco {
        id: faixa
        x: 218; y: 0; width: parent.width - 218; height: 66
        readonly property var r: raiz.raid()
        TibiaText {
          anchors { top: parent.top; topMargin: 6; horizontalCenter: parent.horizontalCenter }
          text: faixa.r ? faixa.r.n : ""; color: raiz.dourado; font.bold: true; font.pixelSize: 13
        }
        TibiaText {
          anchors { top: parent.top; topMargin: 26; horizontalCenter: parent.horizontalCenter }
          text: faixa.r ? raiz.textoInfo(faixa.r) : ""; color: raiz.cinzaCap
        }
        TibiaText {
          anchors { top: parent.top; topMargin: 44; left: parent.left; right: parent.right; leftMargin: 6; rightMargin: 6 }
          horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
          text: faixa.r ? raiz.textoDominio(faixa.r)[0] : ""
          color: faixa.r ? raiz.textoDominio(faixa.r)[1] : raiz.cinza
        }
      }

      // ------------------------------------------------ bosses da raid
      Flickable {
        id: flBosses
        x: 218; y: 72; width: parent.width - 218; height: parent.height - 72 - 34
        clip: true
        contentHeight: colBosses.height
        boundsBehavior: Flickable.StopAtBounds
        Column {
          id: colBosses
          width: flBosses.width
          spacing: 6
          Repeater {
            model: faixa.r ? raiz.lista(faixa.r.b) : []
            delegate: Bloco {
              id: carta
              required property var modelData
              required property int index
              readonly property var est: raiz.agora >= 0 ? raiz.estado(modelData) : ["", raiz.cinza]
              readonly property var linhaPub: raiz.dados && raiz.sel >= 0 ? raiz.linhaEntrada(index, "publico") : null
              readonly property var linhaIns: raiz.dados && raiz.sel >= 0 ? raiz.linhaEntrada(index, "instancia") : null
              readonly property bool botoes: linhaPub !== null || linhaIns !== null
              width: colBosses.width
              height: 8 + 44 + 8 + 16 + gradeLoot.height + (botoes ? 40 : 10)
              TibiaText {
                x: 10; y: 8; width: parent.width - 20; elide: Text.ElideRight
                text: carta.modelData.n; color: raiz.dourado; font.bold: true; font.pixelSize: 13
              }
              TibiaText {
                x: 10; y: 28; width: parent.width - 20; elide: Text.ElideRight
                text: carta.est[0]; color: carta.est[1]; font.bold: true
              }
              TibiaText {
                x: 10; y: 44; width: parent.width - 20; elide: Text.ElideRight
                text: (carta.modelData.pub ? "Mundo aberto: " + carta.modelData.pub : "")
                  + (carta.modelData.pub && carta.modelData.ins ? "   -   " : "")
                  + (carta.modelData.ins ? "Instância privada: " + carta.modelData.ins : "")
                color: raiz.cinza
              }
              TibiaText {
                x: 10; y: 62; width: parent.width - 20; elide: Text.ElideRight
                text: raiz.lista(carta.modelData.lo).length > 0 ? "Loot (mais raros primeiro) - passe o mouse para ver a quantidade" : "Sem loot cadastrado."
                color: raiz.cinzaCap
              }
              Flow {
                id: gradeLoot
                x: 6; y: 78; width: parent.width - 12
                spacing: 2
                Repeater {
                  model: raiz.lista(carta.modelData.lo)
                  delegate: Item {
                    id: itemLoot
                    required property var modelData
                    width: 40; height: 50
                    Slot { anchors.horizontalCenter: parent.horizontalCenter; y: 0; ic: Number(itemLoot.modelData.i) || 0 }
                    TibiaText {
                      anchors { horizontalCenter: parent.horizontalCenter } y: 37
                      text: itemLoot.modelData.c; color: raiz.dourado; font.pixelSize: 10
                    }
                  }
                }
              }
              Row {
                visible: carta.botoes
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                spacing: 12
                TibiaButton {
                  visible: carta.linhaPub !== null
                  enabled: raiz.sel >= 0 && raiz.podeEntrar()
                  width: 210; height: 26; text: "Entrar - mundo aberto"
                  onClicked: raiz.entrar(carta.index, "publico")
                }
                TibiaButton {
                  visible: carta.linhaIns !== null
                  enabled: raiz.sel >= 0 && raiz.podeEntrar()
                  width: 210; height: 26; text: "Entrar - instância privada"
                  onClicked: raiz.entrar(carta.index, "instancia")
                }
              }
            }
          }
        }
      }

      // ------------------------------------------------ rodape
      TibiaText {
        x: 0; width: parent.width - 300; y: parent.height - 20
        horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
        readonly property var r: raiz.raid()
        text: !raiz.dados || !r ? "" : (raiz.dados.o !== "scroll" ? "Viajar: use o Raid Teleport Scroll."
          : (!raiz.dados.sc ? "Viajar precisa do Raid Teleport Scroll na mochila." : (!r.ok ? r.tr : "")))
        color: raiz.dados && raiz.dados.o === "scroll" && raiz.dados.sc && r && !r.ok ? raiz.vermelho : raiz.cinza
      }
      Row {
        anchors { right: parent.right; bottom: parent.bottom }
        spacing: 6
        TibiaButton {
          visible: !!raiz.dados && raiz.dados.o === "scroll"
          enabled: !!raiz.dados && !!raiz.dados.sc && !!raiz.raid() && !!raiz.raid().ok
          width: 140; height: 24; text: "Viajar até a raid"
          onClicked: raiz.viajar()
        }
        TibiaButton { width: 70; height: 24; text: "Fechar"; onClicked: raiz.fechar() }
      }
    }
  }
}
