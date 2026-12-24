import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Valkir Covenant em janela compacta no client Global (24/12/2026), o mesmo desenho do game_covenant do OTC.
// Carregado por um Loader no PovTimer.qml. Abre pela Central (carta "Covenant") ou pela Valkir Golden Coin.
//
// Pede "!central q covenant <abrir|ler|tr> [nivel]" pelo chat escondido e lê o JSON de valdraken_covenant em
// <loginWebService>?covenant=<nome> até o sq subir. Ao usar a moeda o servidor manda a ModalWindow "Monster Upgrade":
// esta janela esconde a nativa, responde "Exit" (que não faz nada no servidor) e pede "abrir".
// Contrato do JSON: cabeçalho do covenant_modulo.lua. O servidor monta e confere tudo.
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property int nivel: 0
  property bool aberto: false
  property bool confirmando: false
  property bool esperando: false
  property string erro: ""
  property real sq: 0
  property var chatCtl: null
  property var placeholder: null
  readonly property string tituloNativo: "Monster Upgrade"
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color laranja: "#ff9c6b"
  readonly property color cinza: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"
  readonly property int ativo: dados ? Number(dados.at) || 0 : 0
  readonly property int maximo: dados ? Number(dados.mx) || 0 : 0
  readonly property var efeitos: [
    { n: "Experiência", s: "+", c: verde }, { n: "Dano recebido", s: "+", c: vermelho },
    { n: "Dano causado", s: "-", c: laranja }, { n: "Gold no loot", s: "-", c: laranja }
  ]

  function img(k) { return Qt.resolvedUrl("covenant/" + k + ".png") }
  function lista(v) { return Array.isArray(v) ? v : []; }
  function ef(n, i) { var e = dados ? lista(dados.ef)[n] : null; return e ? Number(e[i]) || 0 : 0; }
  function bloco(i) {
    if (!dados) return null;
    if (i === 0 && nivel === 0 && ativo > 0) return dados.z;
    return lista(dados.cc)[i] || null;
  }
  function escolher(n) {
    if (!dados || esperando) return;
    nivel = Math.max(0, Math.min(maximo, n));
    if (dados.r) { var d = dados; d.r = null; dados = null; dados = d; }
  }

  // ---------------------------------------------------------------- endereço (conf/config.ini), nome e chat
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
  function achar(item, serve, fundo, limite) {
    if (!item || fundo > limite) return null;
    if (serve(item)) return item;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = achar(filhos[i], serve, fundo + 1, limite);
      if (r) return r;
    }
    return null;
  }
  function comando(txt) {
    if (!chatCtl && win) {
      var c = achar(win.contentItem, function(i) { return i.objectName === "chat" && !!i.chatController; }, 0, 60);
      if (c) chatCtl = c.chatController;
    }
    if (!chatCtl || typeof chatCtl.sendKeyword !== "function") return false;
    chatCtl.sendKeyword(txt);
    return true;
  }

  // ---------------------------------------------------------------- a ModalWindow da moeda
  Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: raiz.placeholder === null
    onTriggered: if (raiz.win && raiz.win.contentItem)
      raiz.placeholder = raiz.achar(raiz.win.contentItem, function(i) { return i.objectName === "dialogPlaceholder"; }, 0, 40)
  }
  Connections {
    target: raiz.placeholder
    ignoreUnknownSignals: true
    function onChildrenChanged() { vigia.restart() }
  }
  Timer { interval: 150; repeat: true; running: raiz.placeholder !== null; onTriggered: vigia.restart() }
  Timer {
    id: vigia
    interval: 20
    onTriggered: {
      var item = raiz.achar(raiz.placeholder, function(i) {
        return !!i.controller && i.visible !== false && i.controller.dialogTitle === raiz.tituloNativo;
      }, 0, 4);
      if (item) raiz.tratar(item);
    }
  }
  function tratar(item) {
    var c = item.controller, bs = c.answerButtons || [], b = -1;
    for (var i = 0; i < bs.length; i++) if (String(bs[i]) === "Exit") b = i;
    if (b < 0 || esperando || base.length === 0) return;      // fora do trilho: a nativa fica
    if (!pedir("abrir")) return;                              // sem chat: a nativa fica
    item.opacity = 0; item.enabled = false;
    try { c.answerButtonClicked(b, -1); } catch (x) {}
    item.opacity = 1; item.enabled = true;                    // o client reaproveita o Item: volta visível
  }

  // ---------------------------------------------------------------- pedir e ler
  property int tentativas: 0
  property bool querAbrir: false
  function pedir(acao) {
    if (esperando || nome().length === 0) return false;
    if (!comando("!central q covenant " + acao)) return false;
    erro = ""; esperando = true; tentativas = 0; querAbrir = acao === "abrir";
    leitura.restart();
    return true;
  }
  Timer { id: leitura; interval: 350; onTriggered: raiz.ler() }
  function ler() {
    var n = nome();
    if (base.length === 0 || n.length === 0) { esperando = false; return; }
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4 || !raiz.esperando || raiz.nome() !== n) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      if (d && d.v === 1 && Number(d.sq) > raiz.sq) {
        raiz.sq = Number(d.sq);
        raiz.dados = d;
        raiz.esperando = false;
        if (raiz.querAbrir || (d.r && d.r.ok)) raiz.nivel = Number(d.at) || 0;
        else raiz.nivel = Math.min(raiz.nivel, Number(d.mx) || 0);
        if (raiz.querAbrir) raiz.aberto = true;
        return;
      }
      if (++raiz.tentativas < 12) leitura.restart();
      else { raiz.esperando = false; raiz.erro = "O servidor não respondeu. Tente de novo."; }
    };
    x.open("GET", base + "?covenant=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }
  // a Central chama esta função
  function alternar() { if (aberto) fechar(); else pedir("abrir"); }
  function fechar() { aberto = false; confirmando = false; }
  function trocar() { confirmando = false; pedir("tr " + nivel); }
  function confirmar() {
    if (esperando || !dados) return;
    if (nivel === 0 || Number(dados.pg) !== 1) trocar(); else confirmando = true;
  }

  // saiu do jogo ou trocou de personagem: a janela some
  property string logado: ""
  Timer {
    interval: 500; repeat: true; running: true
    onTriggered: {
      var n = raiz.nome();
      if (n === raiz.logado) return;
      raiz.logado = n;
      raiz.fechar(); raiz.dados = null; raiz.sq = 0; raiz.esperando = false; raiz.erro = "";
    }
  }

  // ---------------------------------------------------------------- peças (as mesmas da Maré)
  component Bloco: Item {
    BorderImage {
      anchors.fill: parent; source: raiz.img("frame-dark")
      border { left: 2; top: 2; right: 2; bottom: 2 }
      horizontalTileMode: BorderImage.Repeat; verticalTileMode: BorderImage.Repeat
    }
  }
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
  component Custo: Bloco {
    id: cu
    property var b: null
    height: 42
    ScalableObjectDisplay {
      x: 6; y: 5; width: 32; height: 32
      showBackground: false; scaleFactor: 1; animated: true
      typeid: cu.b ? Number(cu.b.ic) || 0 : 0
      cumulativeCount: cu.b && Number(cu.b.ic) === 3043 ? 100 : 1
    }
    Meio { y: 6; text: cu.b ? cu.b.q : ""; color: raiz.dourado; font.bold: true }
    Meio { y: 21; text: cu.b ? cu.b.t : ""; color: cu.b && cu.b.ok ? raiz.verde : raiz.vermelho }
  }

  property bool movido: false
  function centralizar(p) {
    if (!p.parent || movido) return;
    p.x = Math.round((p.parent.width - p.width) / 2);
    p.y = Math.round((p.parent.height - p.height) / 2);
  }

  // ---------------------------------------------------------------- janela
  TibiaDialogFrameWithCaption {
    id: painel
    parent: raiz.win ? raiz.win.contentItem : raiz
    visible: raiz.aberto
    onVisibleChanged: if (visible) { raiz.movido = false; raiz.centralizar(painel); painel.forceActiveFocus() }
    focus: visible && !raiz.confirmando
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.fechar() }
    z: 10000
    caption: "Covenant"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 288 + 2 * marginsToContent
    height: topMarginToContent + 356 + marginsToContent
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
      width: 288; height: 356

      Cinza { x: 0; width: 34; height: 36; texto: "-10"; ativo: raiz.nivel > 0; onClicado: raiz.escolher(raiz.nivel - 10) }
      Cinza { x: 39; width: 30; height: 36; texto: "-1"; ativo: raiz.nivel > 0; onClicado: raiz.escolher(raiz.nivel - 1) }
      Bloco {
        x: 74; width: 140; height: 36
        TibiaText {
          anchors.centerIn: parent; font.bold: true; font.pixelSize: 15; color: raiz.dourado
          text: raiz.nivel === 0 ? "Desligado" : String(raiz.nivel)
        }
        MouseArea {
          anchors.fill: parent
          onWheel: (w) => { w.accepted = true; raiz.escolher(raiz.nivel + (w.angleDelta.y > 0 ? 1 : -1)) }
        }
      }
      Cinza { x: 219; width: 30; height: 36; texto: "+1"; ativo: raiz.nivel < raiz.maximo; onClicado: raiz.escolher(raiz.nivel + 1) }
      Cinza { x: 254; width: 34; height: 36; texto: "+10"; ativo: raiz.nivel < raiz.maximo; onClicado: raiz.escolher(raiz.nivel + 10) }

      Bloco {
        y: 42; width: 288; height: 22
        Meio {
          y: 4
          text: raiz.maximo > 0 ? "Ativo: " + (raiz.ativo > 0 ? raiz.ativo : "desligado") + "  ·  Seu máximo: " + raiz.maximo : "Você ainda não tem Covenant"
        }
      }

      Column {
        y: 70; spacing: 3
        Repeater {
          model: 4
          delegate: Bloco {
            id: li
            required property int index
            readonly property var e: raiz.efeitos[index]
            readonly property int a: raiz.ef(raiz.ativo, index)
            readonly property int b: raiz.ef(raiz.nivel, index)
            width: 288; height: 22
            TibiaText { x: 8; y: 4; text: li.e.n; color: raiz.cinza }
            TibiaText {
              id: depois
              anchors { right: parent.right; rightMargin: 8 }
              y: 3; font.bold: true
              text: (li.b > 0 ? li.e.s : "") + li.b + "%"; color: li.b === 0 ? raiz.branco : li.e.c
            }
            TibiaText {
              anchors { right: depois.left; rightMargin: 5 }
              y: 4; color: raiz.cinza
              text: li.a !== li.b ? (li.a > 0 ? li.e.s : "") + li.a + "% »" : ""
            }
          }
        }
      }

      Custo { y: 173; width: 288; b: { raiz.nivel; return raiz.bloco(0) } }
      Custo { y: 218; width: 288; b: raiz.bloco(1) }

      TibiaText {
        y: 264; width: 288; height: 28
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        readonly property var r: raiz.dados ? raiz.dados.r : null
        readonly property string mot: raiz.dados && (raiz.nivel !== 0 || raiz.maximo === 0) ? String(raiz.dados.mot || "") : ""
        text: raiz.erro.length > 0 ? raiz.erro : (raiz.esperando ? "Aguarde..." : (r && r.t ? r.t : (mot.length > 0 ? mot : "Vale só nas criaturas com Covenant.")))
        color: raiz.erro.length > 0 ? raiz.vermelho : (raiz.esperando ? raiz.dourado : (r && r.t ? (r.ok ? raiz.verde : raiz.vermelho) : (mot.length > 0 ? raiz.vermelho : raiz.cinza)))
      }

      Cinza {
        y: 299; width: 288; height: 26
        cor: raiz.dourado; corInativo: "#7a6a4a"
        texto: raiz.nivel === raiz.ativo ? (raiz.nivel === 0 ? "Covenant desligado" : "Nível já ativo") : (raiz.nivel === 0 ? "Desligar Covenant" : "Ativar nível " + raiz.nivel)
        ativo: !!raiz.dados && !raiz.esperando && raiz.nivel !== raiz.ativo && (raiz.nivel === 0 || raiz.dados.ok === true)
        onClicado: raiz.confirmar()
      }
      Cinza { y: 330; width: 141; height: 24; texto: "Desligar"; ativo: raiz.ativo > 0 && !raiz.esperando; onClicado: { raiz.escolher(0); raiz.confirmar() } }
      Cinza { x: 147; y: 330; width: 141; height: 24; texto: "Fechar"; onClicado: raiz.fechar() }
    }

    // ------------------------------------------------ confirmação da troca paga (Enter = Cancelar)
    Rectangle {
      anchors.fill: parent; visible: raiz.confirmando; z: 20001; color: "#a0000000"
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }
    TibiaDialogFrameWithCaption {
      id: conf
      visible: raiz.confirmando
      z: 20002
      caption: "Trocar Covenant"
      source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
      width: 260 + 2 * marginsToContent
      height: topMarginToContent + 142 + marginsToContent
      x: Math.round((painel.width - width) / 2)
      y: Math.round((painel.height - height) / 2)
      focus: visible
      onVisibleChanged: if (visible) forceActiveFocus()
      Keys.onReturnPressed: (e) => { e.accepted = true; raiz.confirmando = false }
      Keys.onEnterPressed: (e) => { e.accepted = true; raiz.confirmando = false }
      Keys.onEscapePressed: (e) => { e.accepted = true; raiz.confirmando = false }
      Item {
        x: conf.marginsToContent; y: conf.topMarginToContent
        width: 260; height: 142
        Meio { y: 0; font.bold: true; font.pixelSize: 15; color: raiz.dourado; text: (raiz.ativo > 0 ? raiz.ativo : "Desligado") + " » " + raiz.nivel }
        Custo { x: 20; y: 24; width: 220; b: raiz.dados ? raiz.lista(raiz.dados.cc)[0] || null : null }
        Meio { y: 72; color: raiz.laranja; text: raiz.dados && raiz.dados.et ? "Próxima troca só em " + raiz.dados.et + "." : "Cada troca de nível é cobrada." }
        Meio { y: 87; color: raiz.laranja; text: "Desligar continua grátis." }
        Cinza { x: 25; y: 114; width: 100; height: 26; texto: "Trocar"; cor: raiz.dourado; onClicado: raiz.trocar() }
        Cinza { x: 135; y: 114; width: 100; height: 26; texto: "Cancelar"; onClicado: raiz.confirmando = false }
      }
    }
  }
}
