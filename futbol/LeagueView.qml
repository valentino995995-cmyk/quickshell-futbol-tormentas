import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Vista de una competición: todas las fechas que vienen hasta el final de
// la temporada (365Scores paginado; respaldo ESPN día a día), agrupadas
// por fecha/fecha numerada. Clic en un partido abre su detalle.
Item {
    id: root

    property var league: null      // { slug, name, table, group }
    property bool active: false
    property var reminders: null
    property var themes: ({})

    property var payload: null
    property bool loading: false
    property string errorText: ""
    property double loadedAt: 0
    property string loadedSlug: ""

    signal backRequested()
    signal openMatch(var m)

    property color bg: "#0d0f13"
    property color card: "#14171d"
    property color line: Qt.rgba(1, 1, 1, 0.07)
    property color pill: Qt.rgba(1, 1, 1, 0.08)
    property color hover: Qt.rgba(1, 1, 1, 0.03)
    property color logoBg: Qt.rgba(1, 1, 1, 0.06)
    property color text: "#f2f4f8"
    property color dim: "#8b93a7"
    property color accent: "#3ddc84"
    property color live: "#ff4d5e"

    property var cmd: [
        "python3", Quickshell.shellDir + "/scripts/league.py",
        league ? String(league.slug) : "",
        league ? String(league.table !== undefined && league.table !== null ? league.table : 0) : "0",
        league ? String(league.name) : ""
    ]

    function timeOf(iso): string {
        var d = new Date(iso);
        return isNaN(d.getTime()) ? "--:--" : Qt.formatDateTime(d, "HH:mm");
    }

    // ── tema de la competición (colores de marca + logo) ──
    function themeFor(slug): var {
        if (themes && slug && themes[slug])
            return themes[slug];
        return null;
    }
    readonly property var th: root.themeFor(league ? league.slug : "")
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
    readonly property color thPrimary: root.colOf(th ? th.primary : "", "#1b2436")
    readonly property color thSecondary: root.colOf(th ? th.secondary : "", "#2a3555")
    readonly property color thAccent: root.colOf(th ? th.accent : "", root.accent)
    function withA(c, a): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function compLogo(): string {
        if (payload && payload.theme && payload.theme.logo)
            return String(payload.theme.logo);
        return th ? (th.logo || "") : "";
    }
    function compPhoto(): string {
        return (payload && payload.theme && payload.theme.photo) ? String(payload.theme.photo) : "";
    }
    function compPhotoCredit(): string {
        var src = (payload && payload.theme && payload.theme.photoSource) ? String(payload.theme.photoSource) : "";
        if (src.indexOf("uefa.com") >= 0)
            return "Imagen: UEFA.com";
        if (src.length > 0)
            return "Foto: Wikimedia Commons";
        return "";
    }

    function dayOf(iso): string {
        var d = new Date(iso);
        if (isNaN(d.getTime()))
            return "";
        var n = new Date();
        var d0 = new Date(n.getFullYear(), n.getMonth(), n.getDate());
        var dm = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        var days = Math.round((dm - d0) / 86400000);
        if (days === 0)
            return "Hoy";
        if (days === 1)
            return "Mañana";
        var dias = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"];
        return dias[d.getDay()] + " " + d.getDate() + " " + ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"][d.getMonth()];
    }

    function isReminder(m): bool {
        return reminders ? reminders.has(m) : false;
    }
    function toggleReminder(m): void {
        if (reminders)
            reminders.toggle(m);
    }

    readonly property var rows: {
        var p = payload;
        var out = [];
        if (!p || !p.rounds)
            return out;
        for (var i = 0; i < p.rounds.length; i++) {
            var r = p.rounds[i];
            out.push({ kind: "header", label: r.label, count: (r.matches || []).length });
            var ms = r.matches || [];
            for (var j = 0; j < ms.length; j++)
                out.push({ kind: "match", m: ms[j] });
        }
        return out;
    }

    function load(): void {
        if (!active || !league)
            return;
        if (proc.running)
            return;
        if (!payload || (payload.slug && String(payload.slug) !== String(league.slug)))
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
        // respuesta de la liga anterior (cambio rápido de competición):
        // se descarta y se vuelve a pedir la actual
        if (d && d.slug && league && String(d.slug) !== String(league.slug)) {
            load();
            return;
        }
        if (!d || !d.ok) {
            errorText = (d && d.error) ? d.error : "no se pudo cargar la competición";
            return;
        }
        payload = d;
        loadedSlug = d.slug ? String(d.slug) : (league ? String(league.slug) : "");
        loadedAt = Date.now();
    }

    onActiveChanged: {
        if (active) {
            if (league && String(league.slug) !== loadedSlug) {
                payload = null;
                load();
            } else if (!payload || Date.now() - loadedAt > 600000) {
                load();
            }
        }
    }
    onLeagueChanged: {
        if (active && league) {
            if (String(league.slug) !== loadedSlug) {
                payload = null;
                load();
            }
        }
    }
    Component.onCompleted: {
        if (active && league)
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

        // ── barra volver ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 52

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 18
                spacing: 8

                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: backHover.containsMouse ? root.pill : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "←"
                        color: root.dim
                        font.pixelSize: 16
                    }
                    HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.backRequested() }
                }
                Text {
                    text: "Competición"
                    color: root.dim
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "Todas las fechas de la temporada"
                    color: "#586074"
                    font.family: "Inter"
                    font.pixelSize: 10
                }
                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: refreshHover.containsMouse ? root.pill : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "↻"
                        color: root.dim
                        font.pixelSize: 16
                    }
                    HoverHandler { id: refreshHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.load() }
                }
            }
        }

        // ── hero de la competición (tema de marca) ──
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 10
            Layout.preferredHeight: 132
            radius: 16
            clip: true
            border.width: 1
            border.color: root.withA(root.thAccent, 0.35)
            color: root.thPrimary

            Image {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * 0.62
                source: root.compPhoto()
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: 0.55
                visible: status === Image.Ready
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: root.withA(root.thPrimary, 0.97) }
                    GradientStop { position: 0.55; color: root.withA(root.thPrimary, 0.78) }
                    GradientStop { position: 1.0; color: root.withA(root.thSecondary, 0.30) }
                }
            }
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 0
                Rectangle { Layout.fillWidth: true; height: 5; color: root.thPrimary }
                Rectangle { Layout.fillWidth: true; height: 5; color: root.thSecondary }
                Rectangle { Layout.fillWidth: true; height: 5; color: root.thAccent }
            }
            RowLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 14

                Rectangle {
                    width: 80
                    height: 80
                    radius: 40
                    color: Qt.rgba(1, 1, 1, 0.12)
                    border.width: 1
                    border.color: root.withA(root.thAccent, 0.55)
                    Image {
                        anchors.fill: parent
                        anchors.margins: 11
                        source: root.compLogo()
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.compLogo().length === 0
                        text: "🏆"
                        font.pixelSize: 34
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        visible: root.th && root.th.tag && String(root.th.tag).length > 0
                        text: root.th ? String(root.th.tag || "") : ""
                        color: root.thAccent
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 2.5
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.league ? root.league.name : ""
                        color: "#ffffff"
                        font.family: "Inter"
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    Text {
                        visible: root.payload !== null
                        text: root.payload
                              ? (root.payload.count + " partidos · hasta " + root.dayOf(root.payload.endDate) + " · todas las fechas de la temporada")
                              : "Cargando todas las fechas de la temporada…"
                        color: Qt.rgba(1, 1, 1, 0.78)
                        font.family: "Inter"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
            Text {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                visible: root.compPhoto().length > 0
                text: root.compPhotoCredit()
                color: Qt.rgba(1, 1, 1, 0.5)
                font.family: "Inter"
                font.pixelSize: 8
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
                    height: modelData.kind === "header" ? 36 : 54

                    // cabecera de fecha/jornada
                    Item {
                        anchors.fill: parent
                        visible: rowItem.modelData.kind === "header"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 8
                            Text {
                                text: rowItem.modelData.kind === "header" ? rowItem.modelData.label : ""
                                color: root.thAccent
                                font.family: "Inter"
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 0.5
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: rowItem.modelData.kind !== "header" ? ""
                                      : (rowItem.modelData.count + (rowItem.modelData.count === 1 ? " partido" : " partidos"))
                                color: "#5d6579"
                                font.family: "Inter"
                                font.pixelSize: 10
                            }
                        }
                    }

                    // partido
                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        visible: rowItem.modelData.kind === "match"
                        radius: 12
                        color: hover2.containsMouse ? root.withA(root.thPrimary, 0.16) : "transparent"

                        HoverHandler { id: hover2; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: function (point) {
                                if (rowItem.modelData.kind !== "match")
                                    return;
                                if (point.position.x > rowItem.width - 72)
                                    return;
                                root.openMatch(rowItem.modelData.m);
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 9
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: root.logoBg
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        source: rowItem.modelData.kind === "match" ? rowItem.modelData.m.home.logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: rowItem.modelData.kind === "match" ? rowItem.modelData.m.home.short : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }

                            ColumnLayout {
                                Layout.preferredWidth: 92
                                spacing: 1
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: {
                                        if (rowItem.modelData.kind !== "match") return "";
                                        var m = rowItem.modelData.m;
                                        if (m.state === "pre") return root.timeOf(m.date);
                                        return (m.homeScore !== "" && m.homeScore !== undefined ? m.homeScore : "0")
                                               + " - " + (m.awayScore !== "" && m.awayScore !== undefined ? m.awayScore : "0");
                                    }
                                    color: rowItem.modelData.kind === "match" && rowItem.modelData.m.state === "post"
                                           ? "#a9b1c4" : root.text
                                    font.family: "Inter"
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: {
                                        if (rowItem.modelData.kind !== "match") return "";
                                        var mm = rowItem.modelData.m;
                                        if (mm.state === "in") return mm.detail || "EN VIVO";
                                        if (mm.state === "post") return "Final";
                                        return root.dayOf(mm.date);
                                    }
                                    color: rowItem.modelData.kind === "match" && rowItem.modelData.m.state === "in"
                                           ? root.live : "#6c7488"
                                    font.family: "Inter"
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 9
                                layoutDirection: Qt.RightToLeft
                                Rectangle {
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: root.logoBg
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        source: rowItem.modelData.kind === "match" ? rowItem.modelData.m.away.logo : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: rowItem.modelData.kind === "match" ? rowItem.modelData.m.away.short : ""
                                    color: root.text
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideLeft
                                    maximumLineCount: 1
                                }
                            }

                            Rectangle {
                                visible: rowItem.modelData.kind === "match"
                                         && rowItem.modelData.m.state === "pre"
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 13
                                color: root.isReminder(rowItem.modelData.m)
                                       ? Qt.rgba(0.24, 0.86, 0.52, 0.16)
                                       : (bellHover2.containsMouse ? root.pill : "transparent")
                                Text {
                                    anchors.centerIn: parent
                                    text: root.isReminder(rowItem.modelData.m) ? "🔔" : "🔕"
                                    font.pixelSize: 12
                                    opacity: root.isReminder(rowItem.modelData.m) ? 1.0 : 0.5
                                }
                                HoverHandler { id: bellHover2; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: root.toggleReminder(rowItem.modelData.m)
                                }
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
                text: "Cargando todas las fechas…"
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
                      ? ("No pude cargar esta competición\n" + root.errorText)
                      : "No quedan partidos en esta competición esta temporada"
                color: root.errorText.length > 0 ? "#ff8087" : root.dim
                font.family: "Inter"
                font.pixelSize: 12
            }
        }
    }
}
