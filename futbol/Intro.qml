import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Animación de bienvenida cuando Perú juega: se muestra al iniciar sesión.
Item {
    id: root

    property bool open: false
    property var matchInfo: null
    signal dismissed()

    readonly property var me: {
        if (!matchInfo) return null;
        return matchInfo.isPeru ? (matchInfo.home.id === "211" ? matchInfo.home : matchInfo.away) : null;
    }
    readonly property var rival: {
        if (!matchInfo) return null;
        return matchInfo.home.id === "211" ? matchInfo.away : matchInfo.home;
    }
    readonly property string when: {
        if (!matchInfo) return "";
        var d = new Date(matchInfo.date);
        return isNaN(d.getTime()) ? "" : Qt.formatDateTime(d, "HH:mm");
    }

    // Una ventana por pantalla: la bienvenida se ve en todos los monitores.
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.open
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "futbol-intro"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.72
            MouseArea {
                anchors.fill: parent
                onClicked: root.dismissed()
            }
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(1020, parent.width - 120)
            height: Math.min(480, parent.height - 140)
            radius: 26
            clip: true
            border.width: 1
            border.color: Qt.rgba(1,1,1,0.12)

            // ── césped ─────────────────────────────────────────────────────
            Rectangle {
                anchors.fill: parent
                radius: card.radius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#1f8a49" }
                    GradientStop { position: 1.0; color: "#0f5430" }
                }
            }
            // franjas de césped
            Row {
                anchors.fill: parent
                Repeater {
                    model: 10
                    Rectangle {
                        width: card.width / 10
                        height: card.height
                        color: "#ffffff"
                        opacity: index % 2 === 0 ? 0.035 : 0
                    }
                }
            }
            // líneas del campo
            Rectangle {
                anchors.centerIn: parent
                width: Math.round(card.width * 0.16)
                height: width
                radius: width / 2
                color: "transparent"
                border.width: 2
                border.color: Qt.rgba(1,1,1,0.13)
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 2
                height: parent.height
                color: Qt.rgba(1,1,1,0.09)
            }
            // viñeta
            Rectangle {
                anchors.fill: parent
                radius: card.radius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0,0,0,0.60) }
                    GradientStop { position: 0.45; color: Qt.rgba(0,0,0,0.10) }
                    GradientStop { position: 1.0; color: Qt.rgba(0,0,0,0.42) }
                }
            }

            // ── confeti ────────────────────────────────────────────────────
            Item {
                id: confetti
                anchors.fill: parent
                clip: true
                Repeater {
                    model: 26
                    Rectangle {
                        id: flake
                        required property int index
                        width: 5 + (index % 3) * 3
                        height: width * 0.6
                        radius: 2
                        color: index % 3 === 0 ? "#ffffff" : "#e0102a"
                        opacity: 0.85
                        x: ((flake.index * 137) % 100) / 100 * confetti.width
                        y: -20

                        SequentialAnimation {
                            running: true
                            loops: Animation.Infinite
                            PauseAnimation { duration: (flake.index * 173) % 2600 }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: flake
                                    property: "y"
                                    from: -20
                                    to: confetti.height + 20
                                    duration: 2600 + (flake.index % 5) * 420
                                    easing.type: Easing.InQuad
                                }
                                NumberAnimation {
                                    target: flake
                                    property: "rotation"
                                    from: 0
                                    to: 540 + (flake.index % 4) * 180
                                    duration: 2600 + (flake.index % 5) * 420
                                }
                            }
                        }
                    }
                }
            }

            // ── contenido ──────────────────────────────────────────────────
            ColumnLayout {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 44
                spacing: 2

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    // bandera del Perú
                    Rectangle {
                        width: 44
                        height: 28
                        radius: 4
                        border.width: 1
                        border.color: Qt.rgba(1,1,1,0.19)
                        Row {
                            anchors.fill: parent
                            Rectangle { width: parent.width / 3; height: parent.height; color: "#d91023" }
                            Rectangle { width: parent.width / 3; height: parent.height; color: "#ffffff" }
                            Rectangle { width: parent.width / 3; height: parent.height; color: "#d91023" }
                        }
                    }
                    Text {
                        text: "HOY JUEGA"
                        color: Qt.rgba(1,1,1,0.9)
                        font.family: "Inter"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        font.letterSpacing: 5
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "PERÚ"
                    color: "#ffffff"
                    font.family: "Inter"
                    font.pixelSize: Math.round(card.height * 0.24)
                    font.weight: Font.Black
                    font.letterSpacing: 6
                    style: Text.Raised
                    styleColor: Qt.rgba(0,0,0,0.38)
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.matchInfo
                          ? "vs " + (root.rival ? root.rival.name.toUpperCase() : "")
                          : "LA BLANQUIRROJA"
                    color: Qt.rgba(1,1,1,0.96)
                    font.family: "Inter"
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: (root.when ? root.when + "  ·  " : "")
                          + (root.matchInfo ? root.matchInfo.league : "Fútbol peruano")
                    color: Qt.rgba(1,1,1,0.75)
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.letterSpacing: 1.5
                }

                Item { Layout.preferredHeight: 6 }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "¡VAMOS BLANQUIRROJA!"
                    color: "#ff8a92"
                    font.family: "Inter"
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    font.letterSpacing: 2
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.55; duration: 900; easing.type: Easing.InOutQuad }
                        NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutQuad }
                    }
                }
            }

            // ── balón ──────────────────────────────────────────────────────
            Item {
                id: ball
                width: 68
                height: 68
                x: -80
                y: card.height - 132

                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d");
                        var r = width / 2;
                        ctx.reset();
                        ctx.clearRect(0, 0, width, height);
                        // sombra
                        ctx.beginPath();
                        ctx.arc(r, r, r - 1, 0, Math.PI * 2);
                        ctx.fillStyle = "#f8f8f4";
                        ctx.fill();

                        function penta(cx, cy, rad, rot, fill) {
                            ctx.beginPath();
                            for (var i = 0; i < 5; i++) {
                                var a = rot + i * 2 * Math.PI / 5;
                                var px = cx + Math.cos(a) * rad;
                                var py = cy + Math.sin(a) * rad;
                                if (i === 0) ctx.moveTo(px, py);
                                else ctx.lineTo(px, py);
                            }
                            ctx.closePath();
                            ctx.fillStyle = fill;
                            ctx.fill();
                        }
                        penta(r, r, r * 0.36, -Math.PI / 2, "#15181d");
                        for (var k = 0; k < 5; k++) {
                            var ang = -Math.PI / 2 + k * 2 * Math.PI / 5;
                            penta(r + Math.cos(ang) * r * 0.68,
                                  r + Math.sin(ang) * r * 0.68,
                                  r * 0.24, ang, "#15181d");
                        }
                        // brillo
                        ctx.beginPath();
                        ctx.arc(r * 0.72, r * 0.66, r * 0.22, 0, Math.PI * 2);
                        ctx.fillStyle = Qt.rgba(1,1,1,0.33);
                        ctx.fill();
                    }
                }

                ParallelAnimation {
                    running: root.open
                    loops: Animation.Infinite
                    NumberAnimation {
                        target: ball
                        property: "x"
                        from: -90
                        to: card.width + 90
                        duration: 5200
                        easing.type: Easing.Linear
                    }
                    NumberAnimation {
                        target: ball
                        property: "rotation"
                        from: 0
                        to: 900
                        duration: 5200
                    }
                    SequentialAnimation {
                        NumberAnimation {
                            target: ball
                            property: "y"
                            from: card.height - 130
                            to: card.height - 300
                            duration: 620
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: ball
                            property: "y"
                            from: card.height - 300
                            to: card.height - 130
                            duration: 620
                            easing.type: Easing.InQuad
                        }
                        NumberAnimation {
                            target: ball
                            property: "y"
                            from: card.height - 130
                            to: card.height - 220
                            duration: 380
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: ball
                            property: "y"
                            from: card.height - 220
                            to: card.height - 130
                            duration: 380
                            easing.type: Easing.InQuad
                        }
                        PauseAnimation { duration: 3200 }
                    }
                }
            }

            // brillo de focos del estadio
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(1,1,1,0) }
                    GradientStop { position: 0.5; color: Qt.rgba(1,1,1,0.06) }
                    GradientStop { position: 1.0; color: Qt.rgba(1,1,1,0) }
                }
                SequentialAnimation on x {
                    loops: Animation.Infinite
                    NumberAnimation { from: -card.width * 0.6; to: card.width * 0.6; duration: 4200; easing.type: Easing.InOutSine }
                    NumberAnimation { from: card.width * 0.6; to: -card.width * 0.6; duration: 4200; easing.type: Easing.InOutSine }
                }
            }
        }
        }
    }

    // cerrar solo
    Timer {
        interval: 16000
        running: root.open
        onTriggered: root.dismissed()
    }
}
