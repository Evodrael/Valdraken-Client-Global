import QtQuick
import "qrc:/qt/qml/qmlcomponents/qml/"

// Janela do !mybonus no client Global (30/11/2026, test server). Mesmo arranjo do mod game_mybonus do OTC.
// Carregado pelo PovTimer.qml (hospedeiro dos modulos do Valdraken no minimapa).
// Como abre: o servidor continua mandando o texto do !mybonus (client sem este arquivo ve o texto, como antes). Este
// modulo vigia o "dialogPlaceholder" da tela de jogo; quando nasce um dialogo de texto que comeca com
// "Valdraken - Outfit & Mount Bonus", pede <loginWebService>?mybonus=<nome> (JSON que o mybonus.lua grava na tabela
// valdraken_mybonus logo antes de mandar o texto) e, se veio, fecha o texto e mostra esta janela.
// JSON: {v, f = aba inicial, st = staff, xo/xm/xv/xt = exp, cap, a = [[rotulo, valor]], d = textos de bonus,
//        o/m = [[look, nome, exp, indice em d]]}
Item {
  id: raiz
  width: 0; height: 0

  property var win: Window.window
  property string base: ""
  property var dados: null
  property bool aberto: false
  property string aba: "o"
  property string busca: ""
  property Item placeholder: null
  readonly property string marca: "Valdraken - Outfit & Mount Bonus"
  // 10/12/2026: o servidor passou a mandar o titulo em portugues; aceitar os dois
  readonly property string marca2: "Valdraken - Bônus de Outfits e Montarias"
  readonly property color dourado: "#f2d38a"
  readonly property color cinza: "#c0c0c0"
  readonly property color apagado: "#8a8a8a"

  onVisibleChanged: if (!visible) aberto = false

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

  // ---------------------------------------------------------------- vigia do texto do !mybonus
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

  property var jaVisto: null   // o controller do texto que ja tratamos (evita pedir duas vezes o mesmo)

  function textoDoMyBonus(item, fundo) {
    if (!item || fundo > 4) return null;
    var c = item.controller;
    if (c && c.modelData && typeof c.modelData.editText === "string" && (c.modelData.editText.indexOf(marca) === 0 || c.modelData.editText.indexOf(marca2) === 0)) return c;
    var filhos = item.children || [];
    for (var i = 0; i < filhos.length; i++) {
      var r = textoDoMyBonus(filhos[i], fundo + 1);
      if (r) return r;
    }
    return null;
  }

  Timer {
    id: vigia
    interval: 40
    onTriggered: {
      var c = raiz.textoDoMyBonus(raiz.placeholder, 0);
      if (!c || c === raiz.jaVisto) return;
      raiz.jaVisto = c;
      raiz.carregar(c);
    }
  }

  // 10/12/2026: a Central pede "!mybonus modulo" (o servidor so grava o JSON, sem o texto) e chama isto: le
  // o JSON depois de 900 ms, sem a janela de texto piscar
  function abrirDireto() { leituraDireta.restart() }
  Timer { id: leituraDireta; interval: 900; onTriggered: raiz.carregar(null) }

  function carregar(controller) {
    var n = nome();
    if (base.length === 0 || n.length === 0) return;
    var x = new XMLHttpRequest;
    x.onreadystatechange = function() {
      if (x.readyState !== 4 || x.status !== 200) return;
      var d = null;
      try { d = JSON.parse(x.responseText); } catch (e) { d = null; }
      if (!d || d.v !== 1) return;   // sem dado: o texto fica aberto, como no client sem o modulo
      try { controller.abortEditing(); } catch (e2) {}
      raiz.dados = d;
      raiz.aba = (d.f === "m") ? "m" : "o";
      raiz.busca = "";
      campoBusca.clearSearch();
      raiz.aberto = true;
    };
    x.open("GET", base + "?mybonus=" + encodeURIComponent(n) + "&t=" + Date.now());
    x.send();
  }

  // ---------------------------------------------------------------- formatacao
  function num(v) {
    v = Number(v) || 0;
    var s = (Math.round(v * 100) / 100).toString();
    return s.replace(".", ",");
  }
  function pct(v) { return "+" + num(v) + "%"; }
  function semAcento(s) {
    return String(s).toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "");
  }

  function cartoes() {
    if (!dados) return [];
    var no = (dados.o || []).length, nm = (dados.m || []).length, vip = Number(dados.xv) || 0;
    return [
      { t: "Experiência total", v: pct(dados.xt), s: "somando tudo", d: true },
      { t: "Outfits", v: dados.st === 1 ? "staff" : pct(dados.xo), s: no + (no === 1 ? " outfit" : " outfits") },
      { t: "Montarias", v: pct(dados.xm), s: nm + (nm === 1 ? " montaria" : " montarias") },
      { t: "VIP", v: vip > 0 ? pct(vip) : "--", s: vip > 0 ? "ativo" : "sem VIP" }
    ];
  }

  function listaAtual() {
    if (!dados) return [];
    var fonte = aba === "o" ? (dados.o || []) : (dados.m || []), d = dados.d || [], r = [];
    var b = semAcento(busca);
    for (var i = 0; i < fonte.length; i++) {
      var e = fonte[i], txt = d[e[3]] || "";
      if (b.length === 0 || semAcento(e[1]).indexOf(b) >= 0 || semAcento(txt).indexOf(b) >= 0)
        r.push({ look: e[0], nome: e[1], xp: Number(e[2]) || 0, txt: txt });
    }
    return r;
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
    caption: "Meus bônus"
    source: "qrc:/images/skin/classic/dialog-frame-borderimage.png"
    width: 780
    height: 600
    focus: visible
    Keys.onEscapePressed: raiz.aberto = false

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

      // resumo: 4 cartoes
      Row {
        id: resumo
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 62
        spacing: 6
        Repeater {
          model: raiz.cartoes()
          delegate: Item {
            required property var modelData
            width: (resumo.width - 3 * resumo.spacing) / 4
            height: resumo.height
            TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: modelData.d ? 0.9 : 0.55; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
            Rectangle { anchors.fill: parent; anchors.margins: 2; visible: modelData.d === true; color: "#302a2210"; border.color: "#8a6a2a" }
            TibiaText {
              id: ct
              anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 6 }
              text: modelData.t; color: "#9a9a9a"
            }
            TibiaText {
              id: cv
              anchors { horizontalCenter: parent.horizontalCenter; top: ct.bottom; topMargin: 2 }
              text: modelData.v; color: modelData.d ? "#ffe08a" : raiz.dourado
              font.pixelSize: 15; font.bold: true
            }
            TibiaText {
              anchors { horizontalCenter: parent.horizontalCenter; top: cv.bottom; topMargin: 1 }
              text: modelData.s; color: raiz.apagado
            }
          }
        }
      }

      // atributos (coluna da esquerda)
      TibiaFrame2PixelUpFilledWithCaption {
        id: caixaAtributos
        anchors { left: parent.left; top: resumo.bottom; topMargin: 8; bottom: separador.top; bottomMargin: 8 }
        width: 230
        caption: "Atributos"
        source: "qrc:/images/2pixel-up-frame-borderimage.png"

        TibiaScrollView {
          anchors.fill: parent
          anchors.topMargin: caixaAtributos.captionHeight + 4
          anchors.leftMargin: 4; anchors.rightMargin: 2; anchors.bottomMargin: 4
          contentWidth: availableWidth
          Column {
            width: parent.width
            Repeater {
              model: raiz.dados ? (raiz.dados.a || []) : []
              delegate: Rectangle {
                required property var modelData
                required property int index
                width: parent ? parent.width : 0
                height: 17
                color: index % 2 ? "#14ffffff" : "transparent"
                TibiaText {
                  anchors { left: parent.left; leftMargin: 3; right: av.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                  text: modelData[0]; color: raiz.cinza; elide: Text.ElideRight
                }
                TibiaText {
                  id: av
                  anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
                  text: modelData[1]; color: raiz.dourado
                }
              }
            }
            TibiaText {
              visible: raiz.dados !== null && (raiz.dados.a || []).length === 0
              text: "Nenhum"; color: raiz.apagado; leftPadding: 3
            }
          }
        }
      }

      // abas + busca
      TibiaTabBar {
        id: abas
        anchors { left: caixaAtributos.right; leftMargin: 8; top: caixaAtributos.top }
        width: 290
        currentIndex: raiz.aba === "m" ? 1 : 0
        onCurrentIndexChanged: raiz.aba = currentIndex === 1 ? "m" : "o"
        TibiaTabButton { width: 145; text: "Outfits (" + (raiz.dados ? (raiz.dados.o || []).length : 0) + ")" }
        TibiaTabButton { width: 145; text: "Montarias (" + (raiz.dados ? (raiz.dados.m || []).length : 0) + ")" }
      }

      // Busca DESLIGADA no Global (30/11/2026): o client.exe manda todo o teclado para o chat enquanto nao ha um
      // dialogo nativo aberto. Testado com TibiaTextSearchField, TibiaTextField + forceActiveFocus e a janela dentro
      // do dialogPlaceholder: o texto sempre caiu no chat. No OTC a busca funciona.
      TibiaTextField {
        id: campoBusca
        visible: false
        anchors { left: abas.right; leftMargin: 8; right: parent.right; verticalCenter: abas.verticalCenter }
        placeholderText: "Buscar..."
        selectByMouse: true
        onTextChanged: raiz.busca = text
        Keys.onEscapePressed: { if (text.length) text = ""; else raiz.aberto = false }
        function clearSearch() { text = "" }
        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton
          onPressed: (m) => { campoBusca.forceActiveFocus(); m.accepted = false }
        }
      }

      TibiaFrame2PixelUpFilled {
        id: caixaLista
        anchors { left: abas.left; right: parent.right; top: abas.bottom; topMargin: 4; bottom: caixaAtributos.bottom }
        source: "qrc:/images/2pixel-up-frame-borderimage.png"

        TibiaScrollView {
          anchors.fill: parent
          anchors.margins: 4
          contentWidth: availableWidth

          ListView {
            id: lista
            width: parent ? parent.width : 0
            clip: true
            spacing: 2
            model: raiz.listaAtual()
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
              required property var modelData
              required property int index
              width: lista.width
              height: 40
              TibiaFrame2PixelUpFilled { anchors.fill: parent; opacity: index % 2 ? 0.55 : 0.35; source: "qrc:/images/2pixel-up-frame-borderimage.png" }
              OutfitAppearanceInstanceRenderer {
                id: previa
                x: 2; width: 36; height: 36
                anchors.verticalCenter: parent.verticalCenter
                outfitId: modelData.look || 0
                showNoOutfitImage: false
                shrinkToFit: true
                headColor: "#ffffff"; torsoColor: "#ffffff"; legsColor: "#ffffff"; detailColor: "#ffffff"
              }
              TibiaText {
                id: rx
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: modelData.xp > 0 ? raiz.pct(modelData.xp) + " exp" : ""
                color: modelData.xp >= 10 ? "#ffcf4a" : modelData.xp >= 5 ? "#b6e36b" : "#8fd16a"
                font.bold: true
              }
              TibiaText {
                id: rn
                anchors { left: previa.right; leftMargin: 6; right: rx.left; rightMargin: 6; top: parent.top; topMargin: 5 }
                text: modelData.nome; color: raiz.dourado; elide: Text.ElideRight
              }
              TibiaText {
                anchors { left: rn.left; right: rn.right; top: rn.bottom; topMargin: 1 }
                text: modelData.txt.length ? modelData.txt : "só experiência"
                color: "#a8a8a8"; elide: Text.ElideRight
              }
            }
          }
        }

        TibiaText {
          anchors.centerIn: parent
          visible: raiz.dados !== null && lista.count === 0
          color: raiz.apagado
          text: raiz.busca.length ? "Nada encontrado." : (raiz.aba === "o" ? "Você não tem outfit com bônus." : "Você não tem montaria com bônus.")
        }
      }

      TibiaHorizontalSeparator {
        id: separador
        anchors { left: parent.left; right: parent.right; bottom: fechar.top; bottomMargin: 8 }
      }

      TibiaText {
        anchors { left: parent.left; right: fechar.left; rightMargin: 8; verticalCenter: fechar.verticalCenter }
        color: raiz.apagado
        text: raiz.dados && raiz.dados.st === 1 ? "Personagens da staff não recebem bônus de outfit."
          : "Na aba Bônus ativo você escolhe a outfit, a montaria e a mochila que valem agora."
      }

      TibiaButton {
        id: fechar
        anchors { right: parent.right; bottom: parent.bottom }
        width: 64
        text: "Fechar"
        onClicked: raiz.aberto = false
      }
    }
  }
}
