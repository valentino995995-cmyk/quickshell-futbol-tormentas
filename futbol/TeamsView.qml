import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Sección Equipos: clubes de las ligas del panel y selecciones divididas
// por confederación (CONMEBOL, UEFA, CONCACAF, AFC, CAF, OFC).
Item {
    id: root

    property bool active: false
    property var payload: null
    property bool loading: false
    property string errorText: ""

    property string section: "clubes"      // clubes | paises
    property string search: ""

    signal openTeam(var t)

    property color card: "#14171d"
    property color line: Qt.rgba(1, 1, 1, 0.07)
    property color pill: Qt.rgba(1, 1, 1, 0.08)
    property color pillBorder: Qt.rgba(1, 1, 1, 0.13)
    property color hover: Qt.rgba(1, 1, 1, 0.03)
    property color logoBg: Qt.rgba(1, 1, 1, 0.06)
    property color text: "#f2f4f8"
    property color dim: "#8b93a7"
    property color accent: "#3ddc84"

    property var cmd: ["python3", Quickshell.shellDir + "/scripts/teams.py"]

    function colOf(s, fb): color {
        if (!s)
            return fb;
        var h = String(s).replace("#", "");
        if (h === "000000" || h === "ffffff" || h.length !== 6)
            return fb;
        var n = parseInt(h, 16);
        if (isNaN(n))
            return fb;
        return Qt.rgba(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1);
    }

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
            errorText = (d && d.error) ? d.error : "no se pudieron cargar los equipos";
            return;
        }
        payload = d;
    }

    function groups(): var {
        if (!payload)
            return [];
        var src = section === "paises" ? payload.paises : payload.clubes;
        return src ? src : [];
    }

    readonly property var rows: {
        var p = payload;
        var sec = section;
        var q = (search || "").toLowerCase();
        var out = [];
        if (!p)
            return out;
        var gs = sec === "paises" ? p.paises : p.clubes;
        if (!gs)
            return out;
        for (var i = 0; i < gs.length; i++) {
            var g = gs[i];
            var label = sec === "paises" ? g.confed : g.league;
            var matched = [];
            var ts = g.teams || [];
            for (var j = 0; j < ts.length; j++) {
                var t = ts[j];
                if (q.length > 0) {
                    var hay = (t.name + " " + (t.abbr || "") + " " + (t.location || "")).toLowerCase();
                    if (hay.indexOf(q) < 0)
                        continue;
                }
                matched.push(t);
            }
            if (matched.length === 0)
                continue;
            out.push({ kind: "header", label: label, count: matched.length, slug: g.slug });
            for (var k = 0; k < matched.length; k++)
                out.push({ kind: "team", t: matched[k] });
        }
        return out;
    }

    onActiveChanged: {
        if (active && !payload)
            load();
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── subpestañas + buscador ──
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.topMargin: 10
            Layout.bottomMargin: 8
            spacing: 8

            Rectangle {
                implicitWidth: clubesTxt.implicitWidth + 24
                implicitHeight: 30
                radius: 15
                color: root.section === "clubes" ? root.pill : "transparent"
                border.width: 1
                border.color: root.section === "clubes" ? root.pillBorder : "transparent"
                Text {
                    id: clubesTxt
                    anchors.centerIn: parent
                    text: "🏟️ Clubes"
                    color: root.section === "clubes" ? root.text : root.dim
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: root.section === "clubes" ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.section = "clubes"
                }
            }
            Rectangle {
                implicitWidth: paisesTxt.implicitWidth + 24
                implicitHeight: 30
                radius: 15
                color: root.section === "paises" ? root.pill : "transparent"
                border.width: 1
                border.color: root.section === "paises" ? root.pillBorder : "transparent"
                Text {
                    id: paisesTxt
                    anchors.centerIn: parent
                    text: "🌎 Países"
                    color: root.section === "paises" ? root.text : root.dim
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: root.section === "paises" ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.section = "paises"
                }
            }

            Text {
                visible: root.payload !== null
                text: root.section === "paises"
                      ? ((root.payload ? root.payload.countryCount : 0) + " selecciones · 6 confederaciones")
                      : ((root.payload ? root.payload.clubCount : 0) + " clubes")
                color: "#586074"
                font.family: "Inter"
                font.pixelSize: 10
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredWidth: 220
                Layout.preferredHeight: 30
                radius: 15
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: root.line
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6
                    Text { text: "🔍"; font.pixelSize: 11 }
                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        color: root.text
                        font.family: "Inter"
                        font.pixelSize: 12
                        clip: true
                        onTextChanged: root.search = text
                        Text {
                            visible: searchInput.text.length === 0
                            text: "Buscar equipo..."
                            color: "#5d6579"
                            font.family: "Inter"
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.line
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: list
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                topMargin: 4
                bottomMargin: 14
                clip: true
                model: root.rows
                spacing: 0
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: rowItem
                    required property var modelData
                    width: ListView.view ? ListView.view.width : 0
                    height: modelData.kind === "header" ? 36 : 46

                    Item {
                        anchors.fill: parent
                        visible: rowItem.modelData.kind === "header"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 8
                            Rectangle {
                                width: 18
                                height: 4
                                radius: 2
                                color: root.accent
                            }
                            Text {
                                text: rowItem.modelData.kind === "header" ? rowItem.modelData.label : ""
                                color: "#cfd5e2"
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                font.letterSpacing: 0.8
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: rowItem.modelData.kind !== "header" ? ""
                                      : (rowItem.modelData.count + (rowItem.modelData.count === 1 ? " equipo" : " equipos"))
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 10
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        visible: rowItem.modelData.kind === "team"
                        radius: 12
                        color: teamHover.containsMouse ? root.hover : "transparent"

                        HoverHandler { id: teamHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: root.openTeam(rowItem.modelData.t)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            Rectangle {
                                width: 30
                                height: 30
                                radius: 15
                                color: root.colOf(rowItem.modelData.t ? rowItem.modelData.t.color : "", root.logoBg)
                                border.width: 1
                                border.color: root.line
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    source: rowItem.modelData.kind === "team" ? rowItem.modelData.t.logo : ""
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: rowItem.modelData.kind === "team" ? rowItem.modelData.t.name : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                                Text {
                                    visible: rowItem.modelData.kind === "team" && rowItem.modelData.t && rowItem.modelData.t.nickname && rowItem.modelData.t.nickname.length > 0
                                    text: "“" + (rowItem.modelData.t ? (rowItem.modelData.t.nickname || "") : "") + "”"
                                    color: "#5d6579"
                                    font.family: "Inter"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }
                            Rectangle {
                                visible: rowItem.modelData.kind === "team"
                                         && rowItem.modelData.t && rowItem.modelData.t.abbr && rowItem.modelData.t.abbr.length > 0
                                         && rowItem.modelData.t.abbr.length <= 5
                                implicitWidth: abbrTxt.implicitWidth + 12
                                implicitHeight: 20
                                radius: 10
                                color: Qt.rgba(1, 1, 1, 0.06)
                                Text {
                                    id: abbrTxt
                                    anchors.centerIn: parent
                                    text: rowItem.modelData.t ? (rowItem.modelData.t.abbr || "") : ""
                                    color: root.dim
                                    font.family: "Inter"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                            }
                            // franja de color del equipo
                            Rectangle {
                                visible: rowItem.modelData.kind === "team"
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 12
                                radius: 3
                                color: root.colOf(rowItem.modelData.t ? rowItem.modelData.t.color : "", "#39415a")
                                border.width: 1
                                border.color: root.line
                            }
                            Text {
                                text: "›"
                                color: "#3f4655"
                                font.pixelSize: 17
                                Layout.preferredWidth: 8
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.loading && root.rows.length === 0
                text: "Cargando equipos…"
                color: root.dim
                font.family: "Inter"
                font.pixelSize: 13
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 80
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: !root.loading && root.rows.length === 0
                text: root.errorText.length > 0
                      ? ("No pude cargar los equipos\n" + root.errorText)
                      : (root.search.length > 0 ? "Sin equipos que coincidan con la búsqueda" : "Sin datos de equipos")
                color: root.errorText.length > 0 ? "#ff8087" : root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }
        }
    }
}
