import QtQuick

// Relogio do Path of Valdraken no minimapa do client Global (25/11/2026).
// O MinimapPanel.qml patcheado dentro do client.exe tem um Loader que carrega este arquivo de
// <pasta do client.exe>/valdraken/PovTimer.qml. O endereco do servidor sai do conf/config.ini do
// proprio client (loginWebService + "?povtimer=<nome>": o login.php e o caminho que a Cloudflare libera para
// clients sem navegador); o nome do char sai do titulo da janela ("Tibia - <nome>"). O servidor responde
// "<segundos restantes> <duracao total>".
// 26/11/2026 (test server): virou o hospedeiro dos modulos do Valdraken no minimapa. Alem do relogio do PoV,
// carrega da mesma pasta o BonusAtivo.qml (botao "B" do bonus ativo de outfit e montaria), logo abaixo do relogio.
Item {
  id: hospedeiro
  width: 18; height: 18

  Rectangle {
    id: pov
    property var win: Window.window
    property string base: ""
    property string nomeFixo: ""
    property int fim: 0
    property int agora: 0
    property int n: 0
    property int r: fim > agora ? fim - agora : 0
    // 09/12/2026: duas caixas, uma para o tempo e outra (embaixo) para o afixo corrompido da corrida
    property string af: ""
    property string ad: ""
    // 10/12/2026 (auditoria): chave web por login. O site so entrega os dados dos modulos (login.php?central=,
    // ?reset=, ?imbue=...) para quem prova ser o dono do char: sorteia uma chave, manda pelo jogo
    // ("!vdkchave <chave>", silencioso) e passa a mesma chave no pedido do relogio; o site grava um cookie com ela
    // e todos os modulos (mesmo motor QML, mesmo cookie) passam a ser atendidos.
    property string chaveWeb: ""
    property string chaveDe: ""
    property var chatCtl: null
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
    function mandarChave(nome) {
      if (!chatCtl && win) chatCtl = acharChat(win.contentItem, 0);
      if (!chatCtl || typeof chatCtl.sendKeyword !== "function") return;
      var h = "0123456789abcdef", k = "";
      for (var i = 0; i < 32; i++) k += h.charAt(Math.floor(Math.random() * 16));
      chatCtl.sendKeyword("!vdkchave " + k);
      chaveWeb = k; chaveDe = nome;
      n = 14; // o proximo pedido do relogio sai em ~1 s e ja leva a chave
    }
    visible: r > 0
    width: Math.max(caixaTempo.width, af.length ? caixaAfixo.width : 0)
    height: af.length ? caixaAfixo.y + caixaAfixo.height : 16
    color: "transparent"

    Rectangle {
      id: caixaTempo
      width: povT.implicitWidth + 10; height: 16
      color: "#b4000000"; border.color: "#8a6a2a"
      Text {
        id: povT
        anchors.centerIn: parent
        font.pixelSize: 11; font.bold: true
        color: pov.r <= 120 ? "#ff4a4a" : pov.r <= 600 ? "#ffa340" : "#f2d38a"
        text: "PoV  " + Math.floor(pov.r / 3600) + ":" + ("0" + Math.floor(pov.r % 3600 / 60)).slice(-2) + ":" + ("0" + pov.r % 60).slice(-2)
      }
    }
    Rectangle {
      id: caixaAfixo
      // 09/12/2026: so o icone do afixo (af = chaves "k1,k2"); o nome e o efeito ficam na dica
      visible: pov.af.length > 0
      y: caixaTempo.height + 3
      width: linhaIcones.implicitWidth + 6; height: 24
      color: "#b4000000"; border.color: "#7a3aa0"
      Row {
        id: linhaIcones
        anchors.centerIn: parent
        spacing: 2
        Repeater {
          model: pov.af.length ? pov.af.split(",").length : 0
          delegate: Image {
            required property int index
            width: 20; height: 20
            smooth: true; mipmap: true
            source: Qt.resolvedUrl("afixos/" + pov.af.split(",")[index] + ".png")
          }
        }
      }
      MouseArea {
        id: maPov; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton
        onContainsMouseChanged: if (containsMouse) dicaPovCaixa.posicionar()
      }
    }
    // a dica mora na janela (por cima das backpacks e de tudo) e abre para a ESQUERDA do icone
    Rectangle {
      id: dicaPovCaixa
      parent: pov.win ? pov.win.contentItem : pov
      visible: maPov.containsMouse && pov.ad.length > 0 && pov.visible
      z: 10050
      width: 232; height: dicaPov.implicitHeight + 10
      color: "#f0202020"; border.color: "#7a3aa0"
      function posicionar() {
        var p = caixaAfixo.mapToItem(dicaPovCaixa.parent, 0, 0);
        x = Math.max(2, p.x - width - 4);
        y = p.y;
      }
      Text {
        id: dicaPov
        x: 6; y: 5; width: 220
        wrapMode: Text.WordWrap
        font.pixelSize: 11; color: "#e0e0e0"
        text: pov.ad.split(" | ").join("\n")
      }
    }
    function nome() {
      if (nomeFixo.length > 0) return nomeFixo;
      var t = win ? win.title : "", i = t.lastIndexOf(" - ");
      return i < 0 ? "" : t.substring(i + 3);
    }

    Component.onCompleted: {
      var exe = Qt.application.arguments[0].split(String.fromCharCode(92)).join("/");
      var dir = exe.substring(0, exe.lastIndexOf("/"));
      var x = new XMLHttpRequest;
      x.onreadystatechange = function() {
        if (x.readyState != 4) return;
        var m = String(x.responseText).match(/loginWebService=(\S+)/);
        if (m) pov.base = m[1] + "?povtimer=";
      };
      x.open("GET", "file:///" + dir.substring(0, dir.lastIndexOf("/") + 1) + "conf/config.ini");
      x.send();
    }

    Timer {
      interval: 1000; repeat: true; running: true
      onTriggered: {
        pov.agora = Date.now() / 1000;
        var nm = pov.nome();
        if (nm.length > 0 && pov.base.length > 0 && pov.chaveDe !== nm) pov.mandarChave(nm);
        // fora do PoV pergunta a cada 15 s; dentro, a cada 10 s (so para notar a saida: a conta e local)
        if (pov.n++ % (pov.r > 0 ? 10 : 15)) return;
        var nome = pov.nome();
        if (nome.length == 0 || pov.base.length == 0) { pov.fim = 0; return; }
        var x = new XMLHttpRequest;
        x.onreadystatechange = function() {
          if (x.readyState == 4 && x.status == 200) {
            var l = String(x.responseText).split("\n");
            pov.fim = pov.agora + parseInt(l[0]);
            pov.af = l.length > 1 ? l[1] : "";
            pov.ad = l.length > 2 ? l.slice(2).join(" ") : "";
          }
        };
        x.open("GET", pov.base + encodeURIComponent(nome) + (pov.chaveWeb.length > 0 ? "&k=" + pov.chaveWeb : ""));
        x.send();
      }
    }
  }

  Loader {
    id: ldBonus
    y: pov.visible ? pov.height + 3 : 0
    source: Qt.resolvedUrl("BonusAtivo.qml")
  }

  // 30/11/2026 (test server): janela do !mybonus (nao desenha nada no minimapa; so vigia o texto do comando)
  Loader {
    id: ldMyBonus
    source: Qt.resolvedUrl("MyBonus.qml")
  }

  // 02/12/2026 (test server): Estatua do Cartografo em janela (so vigia a ModalWindow da Estatua)
  Loader {
    source: Qt.resolvedUrl("Cartografo.qml")
  }

  // 02/12/2026 (test server): Ressonancia (botao azul acima do "B"; fora do combate, ao lado do B no minimapa)
  Loader {
    id: ldResso
    y: pov.visible ? pov.height + 3 : 0
    source: Qt.resolvedUrl("Ressonancia.qml")
  }

  // 03/12/2026 (test server): Craft das forjas em janela (bigorna azul abaixo do "B"; vigia a ModalWindow das forjas)
  Loader {
    id: ldCraft
    y: pov.visible ? pov.height + 3 : 0
    source: Qt.resolvedUrl("Craft.qml")
  }

  // 06/12/2026 (test server): Bigorna do Selo (fim da Rime) em janela; vigia a ModalWindow "Bigorna do Selo"
  Loader {
    source: Qt.resolvedUrl("Bigorna.qml")
  }

  // 06/12/2026 (test server): Raids em janela; vigia as ModalWindows "Teleporte de Raid" e as das estatuas das raids
  Loader {
    id: ldRaids
    source: Qt.resolvedUrl("Raids.qml")
  }

  // 07/12/2026 (test server): Legendary Tier (aprimorar + transferir) em janela; vigia a cadeia "Legendary Tier"
  Loader {
    id: ldLegendary
    source: Qt.resolvedUrl("Legendary.qml")
  }

  // 08/12/2026 (test server): Pergaminhos de imbuement (!imbue) em janela; vigia a ModalWindow "Pergaminhos de Imbuement"
  Loader {
    id: ldImbue
    source: Qt.resolvedUrl("Imbue.qml")
  }

  // 10/12/2026 (test server): Reset de Personagem (!reset) em janela; vigia as ModalWindows "Reset de Personagem" e "Confirmar reset"
  Loader {
    id: ldReset
    source: Qt.resolvedUrl("Reset.qml")
  }

  // 10/12/2026 (test server): Tasks de kill (!task) em janela; vigia a ModalWindow "Task System" (Choose a task group)
  Loader {
    id: ldTasks
    source: Qt.resolvedUrl("Tasks.qml")
  }

  // 20/12/2026 (test server): Mare Infernal em janela; pede o JSON pelo chat escondido, como a Central
  Loader {
    id: ldMare
    source: Qt.resolvedUrl("Mare.qml")
  }

  // 24/12/2026 (test server): Valkir Covenant em janela; esconde a ModalWindow "Monster Upgrade" da Golden Coin
  Loader {
    id: ldCovenant
    source: Qt.resolvedUrl("Covenant.qml")
  }

  // 20/12/2026 (test server): alerta de sem bless; esconde a ModalWindow "Sem blessings" e mostra a janela com o triangulo
  Loader {
    source: Qt.resolvedUrl("BlessAlerta.qml")
  }

  // 10/12/2026 (test server): Central Valdraken (V + 6 favoritos no painel de combate; paginas e abas Bonus / Forja)
  Loader {
    source: Qt.resolvedUrl("Central.qml")
    onLoaded: item.mods = { bonus: ldBonus, mybonus: ldMyBonus, resso: ldResso, craft: ldCraft, legendary: ldLegendary, imbue: ldImbue, raids: ldRaids, reset: ldReset, tasks: ldTasks, mare: ldMare, covenant: ldCovenant }
  }
}
