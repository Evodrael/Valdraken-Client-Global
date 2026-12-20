import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Maré Infernal em janela no client Global (20/12/2026), o mesmo desenho do game_mare do OTC.
// Carregado por um Loader no PovTimer.qml. Abre pela Central (carta "Maré Infernal").
//
// Sem ModalWindow: pede "!central q mare abrir" / "!central q mare tr <produto>" pelo chat escondido, como a
// Central, e lê o JSON de valdraken_mare_jog em <loginWebService>?mare=<nome> até o sq subir.
// O servidor (mare_modulo.lua) monta tudo e confere tudo; aqui só desenha e devolve o clique.
//
// JSON v1: sq a dia vira ms=[{f,n,l,t,rs}] af=[{k,n,d,t}] am={ms,af} bk bm ar at sup={nv,le,de,da,fa,on}
//          cz gh gm loja=[{k,n,d,id,q,cz,lim,ft,ok,mot}] r={ok,t}
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property var escolhido: null          // produto na confirmação
  property bool esperando: false
  property string erro: ""
  property real sq: 0
  property var chatCtl: null
  readonly property color dourado: "#f2d38a"
  readonly property color verde: "#8fd16a"
  readonly property color vermelho: "#ff6a6a"
  readonly property color laranja: "#ff9c6b"
  readonly property color cinza: "#a8a8a8"
  readonly property color branco: "#dfdfdf"
  readonly property color cinzaCap: "#c0c0c0"

  function img(k) { return Qt.resolvedUrl("mare/" + k + ".png") }
  function lista(v) { return Array.isArray(v) ? v : []; }
  function mares() { return dados ? lista(dados.ms) : []; }
  function afixos() { return dados ? lista(dados.af) : []; }
  function loja() { return dados ? lista(dados.loja) : []; }
  function milhar(v) { return String(Math.floor(Number(v) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, "."); }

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

  // ---------------------------------------------------------------- pedir e ler
  property int tentativas: 0
  function pedir(acao) {
    if (esperando || nome().length === 0) return;
    if (!comando("!central q mare " + acao)) return;
    erro = "";
    esperando = true;
    tentativas = 0;
    leitura.restart();
  }
  Timer { id: leitura; interval: 350; onTriggered: raiz.ler() }
  function ler() {
    var n = nome();
    if (base.length === 0 || n.length === 0) { esperando = false; return; }
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4) return;
      var d = null;
      if (x.status === 200) { try { d = JSON.parse(x.responseText); } catch (e) { d = null; } }
      if (d && d.v === 1 && Number(d.sq) > raiz.sq) {
        raiz.sq = Number(d.sq);
        raiz.dados = d;
        raiz.esperando = false;
        raiz.aberto = true;
        return;
      }
      if (++raiz.tentativas < 12) leitura.restart();
      else { raiz.esperando = false; raiz.erro = "O servidor não respondeu. Tente de novo."; }
    };
    x.open("GET", base + "?mare=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }
  // a Central chama esta função
  function alternar() { if (aberto) fechar(); else pedir("abrir"); }
  function fechar() { aberto = false; escolhido = null; }
  function trocar() {
    var p = escolhido;
    escolhido = null;
    if (p && p.ok) pedir("tr " + p.k);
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

  // ---------------------------------------------------------------- peças (as mesmas do Reset)
  component Moldura: BorderImage {
    border { left: 2; top: 2; right: 2; bottom: 2 }
    horizontalTileMode: BorderImage.Repeat; verticalTileMode: BorderImage.Repeat
  }
  component Bloco: Item { Moldura { anchors.fill: parent; source: raiz.img("frame-dark") } }
  component Caixa: Item {
    id: cx
    property string titulo: ""
    Moldura { anchors.fill: parent; source: raiz.img("frame") }
    BorderImage {
      x: 2; y: 2; width: parent.width - 4; height: 17
      source: raiz.img("header"); border { left: 2; right: 2; top: 0; bottom: 0 }
    }
    TibiaText { x: 0; y: 3; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: cx.titulo; color: raiz.cinzaCap; font.bold: true }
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
  component Numero: Bloco {
    id: nu
    property int valor: 0
    property string rotulo: ""
    property string texto: ""
    width: 114; height: 34
    Meio { y: 3; text: nu.valor === 0 ? "normal" : nu.texto; font.bold: true; color: nu.valor === 0 ? raiz.verde : (nu.valor >= 35 ? raiz.vermelho : raiz.laranja) }
    Meio { y: 17; text: nu.rotulo; color: raiz.cinza }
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
    focus: visible && raiz.escolhido === null
    Keys.onEscapePressed: (e) => { e.accepted = true; raiz.fechar() }
    z: 10000
    caption: "Maré Infernal"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 728 + 2 * marginsToContent
    height: topMarginToContent + 456 + marginsToContent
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
      width: 728; height: 456
      readonly property var d: raiz.dados
      readonly property var sup: d && d.sup ? d.sup : ({})

      // ------------------------------------------------ faixa do topo
      Item {
        width: 728; height: 36
        Moldura { anchors.fill: parent; source: raiz.img("frame") }
        Meio { y: 3; text: conteudo.d ? "Maré de " + conteudo.d.dia : ""; color: raiz.cinzaCap; font.bold: true }
        Meio { y: 18; text: conteudo.d ? "Moedas em dobro  ·  " + conteudo.d.vira + "  ·  entre pelo pedestal da hunt" : ""; color: raiz.cinza }
      }

      // ------------------------------------------------ as 3 Marés
      Caixa {
        x: 0; y: 42; width: 360; height: 159
        titulo: "Marés de hoje"
        Row {
          x: 5; y: 22; spacing: 4
          Repeater {
            model: raiz.mares().length
            delegate: Bloco {
              id: cm
              required property int index
              readonly property var m: raiz.mares()[index]
              width: 114; height: 132
              Meio { y: 5; text: cm.m ? "Level " + raiz.milhar(cm.m.f) : ""; color: raiz.dourado; font.bold: true }
              Image { x: 31; y: 20; width: 52; height: 52; source: cm.m ? raiz.img("e" + cm.m.f) : "" }
              Meio { x: 3; y: 73; width: 108; height: 41; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap; text: cm.m ? cm.m.n : "" }
              Meio {
                y: 115
                text: !cm.m ? "" : (cm.m.l > 0 ? cm.m.l + " de " + cm.m.t + " livres" : "lotada")
                color: cm.m && cm.m.l > 0 ? raiz.verde : raiz.vermelho
              }
            }
          }
        }
      }

      // ------------------------------------------------ afixos
      Caixa {
        x: 0; y: 207; width: 360; height: 171
        titulo: "Afixos de hoje"
        Column {
          x: 5; y: 22; spacing: 3
          Repeater {
            model: raiz.afixos().length
            delegate: Bloco {
              id: ca
              required property int index
              readonly property var a: raiz.afixos()[index]
              width: 350; height: 46
              Image { x: 5; y: 4; width: 38; height: 38; source: ca.a ? Qt.resolvedUrl("afixos/" + ca.a.k + ".png") : "" }
              TibiaText { x: 50; y: 2; text: ca.a ? ca.a.n : ""; color: raiz.dourado; font.bold: true }
              TibiaText { x: 50; y: 16; width: 294; wrapMode: Text.WordWrap; text: ca.a ? ca.a.d : ""; color: raiz.cinza }
            }
          }
        }
      }

      // ------------------------------------------------ você hoje
      Caixa {
        x: 368; y: 42; width: 360; height: 159
        titulo: "Você hoje"
        Meio { y: 22; text: conteudo.d && conteudo.d.bm > 0 ? "Barra de Ameaça" : "Todos os Arautos de hoje caíram" }
        Rectangle {
          id: trilho
          x: 5; y: 38; width: 350; height: 16
          color: "#0b0b0b"; border.width: 1; border.color: "#3a3a3a"
          readonly property real frac: conteudo.d && conteudo.d.bm > 0 ? Math.max(0, Math.min(1, conteudo.d.bk / conteudo.d.bm)) : 1
          Rectangle { x: 2; y: 2; height: 12; width: Math.floor(346 * trilho.frac); color: "#a32a1e" }
          TibiaText {
            anchors.centerIn: parent; color: "#ffffff"
            text: !conteudo.d ? "" : (conteudo.d.bm > 0 ? raiz.milhar(conteudo.d.bk) + " / " + raiz.milhar(conteudo.d.bm) + " abates" : "completa")
          }
        }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 58; spacing: 2
          Repeater {
            model: conteudo.d ? conteudo.d.at : 0
            delegate: Image {
              required property int index
              width: 36; height: 36; source: raiz.img("arauto")
              opacity: conteudo.d && index < conteudo.d.ar ? 1 : 0.25
            }
          }
        }
        Meio {
          y: 98
          text: "Supressão nível " + (conteudo.sup.nv || 1) + "  ·  " + (conteudo.sup.fa || "")
          color: conteudo.sup.on ? raiz.branco : raiz.cinza
        }
        Row {
          x: 5; y: 118; spacing: 4
          Numero { rotulo: "Leech"; valor: conteudo.sup.le || 0; texto: "-" + valor + "%" }
          Numero { rotulo: "Defesa"; valor: conteudo.sup.de || 0; texto: "-" + valor }
          Numero { rotulo: "Criaturas"; valor: conteudo.sup.da || 0; texto: "+" + valor + "%" }
        }
      }

      // ------------------------------------------------ loja
      Caixa {
        x: 368; y: 207; width: 360; height: 171
        titulo: "Trocar Cinzas"
        Row {
          x: 5; y: 22; spacing: 4
          Repeater {
            model: raiz.loja().length
            delegate: Bloco {
              id: cp
              required property int index
              readonly property var p: raiz.loja()[index]
              width: 114; height: 144
              Rectangle {
                x: 39; y: 5; width: 36; height: 36; color: "#70000000"; border.width: 1; border.color: "#30ffffff"
                Image { x: 2; y: 2; width: 32; height: 32; visible: !!cp.p && !cp.p.id; source: raiz.img("seal") }
                ScalableObjectDisplay {
                  x: 2; y: 2; width: 32; height: 32
                  visible: !!cp.p && cp.p.id > 0
                  showBackground: false; scaleFactor: 1; animated: true
                  typeid: cp.p && cp.p.id > 0 ? Number(cp.p.id) : 0
                }
              }
              Meio { x: 2; y: 43; width: 110; height: 41; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap; text: cp.p ? cp.p.q + "x " + cp.p.n : "" }
              Meio { y: 85; font.bold: true; text: cp.p ? cp.p.cz + " Cinzas" : ""; color: cp.p && conteudo.d && conteudo.d.cz >= cp.p.cz ? raiz.dourado : raiz.vermelho }
              Meio { y: 99; text: cp.p ? cp.p.ft + "/" + cp.p.lim + " na semana" : ""; color: raiz.cinza }
              Cinza {
                x: 7; y: 117; width: 100; height: 22
                texto: "Trocar"; cor: raiz.dourado; corInativo: "#7a6a4a"
                ativo: !!cp.p && cp.p.ok === true && !raiz.esperando
                onClicado: raiz.escolhido = cp.p
              }
            }
          }
        }
      }

      // ------------------------------------------------ amanhã e rodapé
      Bloco {
        x: 0; y: 384; width: 728; height: 36
        Meio { y: 4; text: conteudo.d && conteudo.d.am ? "Amanhã: " + raiz.lista(conteudo.d.am.ms).join(", ") : "" }
        Meio { y: 18; text: conteudo.d && conteudo.d.am ? "Afixos: " + raiz.lista(conteudo.d.am.af).join(", ") : ""; color: raiz.cinza }
      }
      BorderImage {
        x: 0; y: 430; width: 170; height: 24
        source: raiz.img("valor"); border { left: 2; top: 2; right: 2; bottom: 2 }
        Image { x: 4; y: 1; width: 22; height: 22; source: raiz.img("cinzas") }
        TibiaText {
          anchors.centerIn: parent; anchors.horizontalCenterOffset: 10
          text: conteudo.d ? raiz.milhar(conteudo.d.cz) + " Cinzas" : ""; color: raiz.dourado; font.bold: true
        }
      }
      TibiaText {
        x: 176; y: 429; width: 376; height: 26
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        readonly property var r: conteudo.d ? conteudo.d.r : null
        text: raiz.erro.length > 0 ? raiz.erro : (raiz.esperando ? "Aguarde..." : (r && r.t ? r.t : (conteudo.d ? "Cinzas de hoje: " + conteudo.d.gh + " de " + conteudo.d.gm : "")))
        color: raiz.erro.length > 0 ? raiz.vermelho : (raiz.esperando ? raiz.dourado : (r && r.t ? (r.ok ? raiz.verde : raiz.vermelho) : raiz.cinza))
      }
      Cinza { x: 558; y: 430; width: 170; height: 24; texto: "Fechar"; onClicado: raiz.fechar() }
    }

    // ------------------------------------------------ confirmação (por cima, centralizada)
    Rectangle {
      anchors.fill: parent
      visible: raiz.escolhido !== null
      color: "#a0000000"
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }
    TibiaDialogFrameWithCaption {
      id: conf
      visible: raiz.escolhido !== null
      z: 2
      caption: "Trocar Cinzas"
      source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
      width: 268 + 2 * marginsToContent
      height: topMarginToContent + 134 + marginsToContent
      x: Math.round((painel.width - width) / 2)
      y: Math.round((painel.height - height) / 2)
      focus: visible
      onVisibleChanged: if (visible) forceActiveFocus()
      Keys.onReturnPressed: (e) => { e.accepted = true; raiz.trocar() }
      Keys.onEnterPressed: (e) => { e.accepted = true; raiz.trocar() }
      Keys.onEscapePressed: (e) => { e.accepted = true; raiz.escolhido = null }
      Item {
        id: cc
        x: conf.marginsToContent; y: conf.topMarginToContent
        width: 268; height: 134
        readonly property var p: raiz.escolhido
        Meio { y: 0; text: cc.p ? cc.p.cz + " Cinzas » " + cc.p.q + "x " + cc.p.n : ""; color: raiz.verde; font.bold: true }
        Meio { y: 17; text: cc.p ? cc.p.d : ""; color: raiz.cinza }
        Bloco {
          x: 50; y: 38; width: 168; height: 42
          Image { x: 6; y: 5; width: 32; height: 32; source: raiz.img("cinzas") }
          TibiaText { x: 42; y: 6; width: 120; horizontalAlignment: Text.AlignHCenter; text: cc.p ? cc.p.cz + " Cinzas" : ""; color: raiz.dourado; font.bold: true }
          TibiaText { x: 42; y: 21; width: 120; horizontalAlignment: Text.AlignHCenter; text: raiz.dados ? "tem " + raiz.milhar(raiz.dados.cz) : ""; color: raiz.verde }
        }
        Meio { y: 86; text: cc.p ? "Trocas desta semana: " + cc.p.ft + " » " + (cc.p.ft + 1) + " de " + cc.p.lim : ""; color: raiz.cinza }
        Cinza { x: 134 - 5 - 100; y: 108; width: 100; height: 26; texto: "Trocar"; cor: raiz.dourado; onClicado: raiz.trocar() }
        Cinza { x: 134 + 5; y: 108; width: 100; height: 26; texto: "Cancelar"; onClicado: raiz.escolhido = null }
      }
    }
  }
}
