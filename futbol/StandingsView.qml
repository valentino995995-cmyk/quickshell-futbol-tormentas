import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Tablas de posiciones (365Scores) con forma reciente:
// verde ✓ victoria, gris = empate, rojo ✕ derrota.
Item {
    id: root

    property var leagues: []
    property var themes: ({})
    property bool active: false

    property int index: 0
    property var payload: null
    property bool loading: false
    property string errorText: ""
    property double loadedAt: 0

    property color card: "#14171d"
    property color line: Qt.rgba(1, 1, 1, 0.07)
    property color pill: Qt.rgba(1, 1, 1, 0.08)
    property color text: "#f2f4f8"
    property color dim: "#8b93a7"
    property color accent: "#3ddc84"
    property color live: "#ff4d5e"

    property var cmd: ["python3", Quickshell.shellDir + "/scripts/standings.py"]

    signal openLeague(var l)

    function load(): void {
        if (proc.running)
            return;
        if (!payload)
            loading = true;
        errorText = "";
        proc.running = true;
    }

    function handle(text): void {
        loading = false;
        if (!text || text.length === 0) {
            errorText = "sin respuesta";
            return;
        }
        var d = null;
        try {
            d = JSON.parse(text);
        } catch (e) {
            errorText = "respuesta inválida";
            return;
        }
        if (!d || !d.ok) {
            errorText = (d && d.error) ? d.error : "no se pudieron cargar las tablas";
            return;
        }
        payload = d;
        loadedAt = Date.now();
    }

    function colOf(s, fb): color {
        if (!s)
            return fb;
        var h = String(s).replace("#", "");
        if (h.length !== 6)
            return fb;
        var n = parseInt(h, 16);
        if (isNaN(n))
            return fb;
        return Qt.rgba(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1);
    }
    function themeOfLeague(idx): var {
        if (!themes || !leagues || idx < 0 || idx >= leagues.length)
            return null;
        var slug = leagues[idx].slug;
        return slug && themes[slug] ? themes[slug] : null;
    }
    function chipColor(idx): color {
        if (root.index !== idx)
            return "transparent";
        var t = root.themeOfLeague(idx);
        return t ? root.colOf(t.primary, root.pill) : root.pill;
    }

    function keyOf(i): string {
        if (!leagues || i < 0 || i >= leagues.length)
            return "";
        return String(leagues[i].table);
    }

    function currentBlock(): var {
        if (!payload || !payload.standings)
            return null;
        var b = payload.standings[keyOf(index)];
        return b ? b : null;
    }

    function rows(): var {
        var b = currentBlock();
        return (b && b.rows) ? b.rows : [];
    }

    function formColor(v): color {
        if (v === 1) return Qt.rgba(0.24, 0.86, 0.52, 0.18);
        if (v === 2) return Qt.rgba(1, 1, 1, 0.10);
        return Qt.rgba(1, 0.3, 0.37, 0.16);
    }
    function formBorder(v): color {
        if (v === 1) return Qt.rgba(0.24, 0.86, 0.52, 0.45);
        if (v === 2) return Qt.rgba(1, 1, 1, 0.18);
        return Qt.rgba(1, 0.3, 0.37, 0.42);
    }
    function formText(v): string {
        if (v === 1) return "✓";
        if (v === 2) return "=";
        return "✕";
    }
    function formInk(v): color {
        if (v === 1) return "#3ddc84";
        if (v === 2) return "#a7aebf";
        return "#ff6b77";
    }

    onActiveChanged: {
        if (active) {
            if (!payload || Date.now() - loadedAt > 300000)
                load();
        }
    }
    Component.onCompleted: {
        if (active)
            load();
    }

    Process {
        id: proc
        command: root.cmd
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.handle(text)
        }
    }

    Timer {
        interval: 300000
        repeat: true
        running: root.active
        onTriggered: root.load()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // selector de liga
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.topMargin: 8
            Layout.bottomMargin: 6
            spacing: 6
            Repeater {
                model: root.leagues
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    implicitWidth: chipText.implicitWidth + 20
                    implicitHeight: 26
                    radius: 13
                    color: root.chipColor(index)
                    border.width: 1
                    border.color: root.index === index ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: modelData.name
                        color: root.index === index ? root.text : root.dim
                        font.family: "Inter"
                        font.pixelSize: 10
                        font.weight: root.index === index ? Font.DemiBold : Font.Normal
                    }
                    TapHandler { onTapped: root.index = index }
                }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                implicitWidth: verFechasTxt.implicitWidth + 16
                implicitHeight: 24
                radius: 12
                color: verFechasHover.containsMouse ? root.pill : "transparent"
                border.width: 1
                border.color: verFechasHover.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : root.line
                Text {
                    id: verFechasTxt
                    anchors.centerIn: parent
                    text: "Ver fechas ›"
                    color: "#9fb2d8"
                    font.family: "Inter"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
                HoverHandler { id: verFechasHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (root.leagues && root.index >= 0 && root.index < root.leagues.length)
                            root.openLeague(root.leagues[root.index]);
                    }
                }
            }
            Text {
                text: root.payload ? "Actualizado" : ""
                color: "#4d5464"
                font.family: "Inter"
                font.pixelSize: 9
            }
        }

        // cabecera de columnas
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.preferredHeight: 26
            color: "transparent"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 6
                spacing: 0
                Text { Layout.preferredWidth: 24; text: "#"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.fillWidth: true; text: "Equipo"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.preferredWidth: 30; horizontalAlignment: Text.AlignHCenter; text: "PJ"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.preferredWidth: 24; horizontalAlignment: Text.AlignHCenter; text: "G"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.preferredWidth: 24; horizontalAlignment: Text.AlignHCenter; text: "E"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.preferredWidth: 24; horizontalAlignment: Text.AlignHCenter; text: "P"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.preferredWidth: 34; horizontalAlignment: Text.AlignHCenter; text: "DG"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
                Text { Layout.preferredWidth: 36; horizontalAlignment: Text.AlignHCenter; text: "PTS"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9; font.weight: Font.Bold }
                Text { Layout.preferredWidth: 92; horizontalAlignment: Text.AlignHCenter; text: "FORMA"; color: "#5d6579"; font.family: "Inter"; font.pixelSize: 9 }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.preferredHeight: 1
            color: root.line
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: table
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 4
                anchors.bottomMargin: 12
                clip: true
                model: root.rows()
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: tr
                    required property var modelData
                    width: table.width
                    height: 34
                    radius: 8
                    color: tHover.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent"

                    HoverHandler { id: tHover }

                    Rectangle {
                        visible: tr.modelData.position <= 4
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 15
                        radius: 1
                        color: root.accent
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 0

                        Text {
                            Layout.preferredWidth: 24
                            text: tr.modelData.position
                            color: tr.modelData.position <= 4 ? root.text : root.dim
                            font.family: "Inter"
                            font.pixelSize: 10
                            font.weight: tr.modelData.position <= 4 ? Font.Bold : Font.Normal
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                color: Qt.rgba(1, 1, 1, 0.06)
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: tr.modelData.logo
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: tr.modelData.name
                                color: root.text
                                font.family: "Inter"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        Text { Layout.preferredWidth: 30; horizontalAlignment: Text.AlignHCenter; text: tr.modelData.pj; color: root.dim; font.family: "Inter"; font.pixelSize: 10 }
                        Text { Layout.preferredWidth: 24; horizontalAlignment: Text.AlignHCenter; text: tr.modelData.g; color: root.text; font.family: "Inter"; font.pixelSize: 10 }
                        Text { Layout.preferredWidth: 24; horizontalAlignment: Text.AlignHCenter; text: tr.modelData.e; color: root.dim; font.family: "Inter"; font.pixelSize: 10 }
                        Text { Layout.preferredWidth: 24; horizontalAlignment: Text.AlignHCenter; text: tr.modelData.p; color: root.dim; font.family: "Inter"; font.pixelSize: 10 }
                        Text {
                            Layout.preferredWidth: 34
                            horizontalAlignment: Text.AlignHCenter
                            text: (tr.modelData.dg > 0 ? "+" : "") + tr.modelData.dg
                            color: tr.modelData.dg > 0 ? "#9fd8b8" : (tr.modelData.dg < 0 ? "#e39aa1" : root.dim)
                            font.family: "Inter"
                            font.pixelSize: 10
                        }
                        Text {
                            Layout.preferredWidth: 36
                            horizontalAlignment: Text.AlignHCenter
                            text: tr.modelData.pts
                            color: root.text
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        RowLayout {
                            Layout.preferredWidth: 92
                            spacing: 4
                            Repeater {
                                model: tr.modelData.form
                                delegate: Rectangle {
                                    required property var modelData
                                    width: 15
                                    height: 15
                                    radius: 4
                                    color: root.formColor(modelData)
                                    border.width: 1
                                    border.color: root.formBorder(modelData)
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.formText(modelData)
                                        color: root.formInk(modelData)
                                        font.family: "Inter"
                                        font.pixelSize: modelData === 2 ? 12 : 9
                                        font.weight: Font.Bold
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.loading && root.rows().length === 0
                text: "Cargando tablas…"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 60
                horizontalAlignment: Text.AlignHCenter
                visible: !root.loading && root.rows().length === 0
                text: root.errorText.length > 0 ? ("No pude cargar las tablas\n" + root.errorText)
                                                : "Sin tabla disponible para esta competición"
                color: root.errorText.length > 0 ? "#ff8087" : root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }
        }
    }
}
