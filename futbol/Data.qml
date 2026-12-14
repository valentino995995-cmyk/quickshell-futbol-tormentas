import QtQuick
import Quickshell
import Quickshell.Io

// Modelo de datos: descarga los marcadores y los normaliza para el panel.
Item {
    id: root

    readonly property var leagues: [
        { slug: "uefa.champions",       name: "Champions League",      group: "clubes", table: 572 },
        { slug: "eng.1",                name: "Premier League",        group: "clubes", table: 7 },
        { slug: "esp.1",                name: "LaLiga",                group: "clubes", table: 11 },
        { slug: "ita.1",                name: "Serie A",               group: "clubes", table: 17 },
        { slug: "ger.1",                name: "Bundesliga",            group: "clubes", table: 25 },
        { slug: "fra.1",                name: "Ligue 1",               group: "clubes", table: 35 },
        { slug: "per.1",                name: "Liga 1 Perú",           group: "clubes", table: 583 },
        { slug: "uefa.europa",          name: "Europa League",         group: "clubes", table: 573 },
        { slug: "fifa.worldq.conmebol", name: "Eliminatorias CONMEBOL", group: "selecciones" },
        { slug: "fifa.worldq.uefa",     name: "Eliminatorias UEFA",    group: "selecciones" },
        { slug: "uefa.nations",         name: "Nations League",        group: "selecciones" },
        { slug: "fifa.friendly",        name: "Amistosos internacionales", group: "selecciones" },
        { slug: "conmebol.america",     name: "Copa América",          group: "selecciones" },
        { slug: "fifa.world",           name: "Copa del Mundo",        group: "selecciones" },
        { slug: "fifa.cwc",             name: "Mundial de Clubes",     group: "clubes" }
    ]

    readonly property var tableLeagues: leagues.filter(function (l) { return l.table !== undefined; })

    // Tema visual por competición: colores de marca + logo oficial (ESPN).
    // primary/secondary degradan el hero; accent se usa en títulos y detalles.
    readonly property var compThemes: ({
        "uefa.champions":    { primary: "#0B1E5B", secondary: "#2749C4", accent: "#8FB4FF", tag: "★ ★ ★ ★ ★", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2.png" },
        "uefa.europa":       { primary: "#151515", secondary: "#8A3A00", accent: "#FF9E3D", tag: "★ ★ ★", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2310.png" },
        "eng.1":             { primary: "#37003C", secondary: "#5F005F", accent: "#00FF85", tag: "PREMIER LEAGUE", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/23.png" },
        "esp.1":             { primary: "#E31B23", secondary: "#FF7A1A", accent: "#FFE81A", tag: "LALIGA", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/15.png" },
        "ita.1":             { primary: "#08263F", secondary: "#006B7A", accent: "#00E5C0", tag: "SERIE A", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/12.png" },
        "ger.1":             { primary: "#A5000D", secondary: "#D20515", accent: "#FFFFFF", tag: "BUNDESLIGA", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/10.png" },
        "fra.1":             { primary: "#0A1530", secondary: "#1D3FAE", accent: "#E8E33C", tag: "LIGUE 1", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/9.png" },
        "per.1":             { primary: "#B30D1B", secondary: "#D91023", accent: "#FFFFFF", tag: "LIGA 1 · PERÚ", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/1813.png" },
        "fifa.worldq.conmebol": { primary: "#003B7A", secondary: "#0057A8", accent: "#FFC72C", tag: "CONMEBOL", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/65.png" },
        "fifa.worldq.uefa":  { primary: "#001E50", secondary: "#0057B8", accent: "#FFD100", tag: "UEFA", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/67.png" },
        "uefa.nations":      { primary: "#0D1B4C", secondary: "#5B21B6", accent: "#FF6AD5", tag: "NATIONS LEAGUE", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/2395.png" },
        "fifa.friendly":     { primary: "#16222E", secondary: "#33506B", accent: "#C9A227", tag: "AMISTOSOS", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/53.png" },
        "conmebol.america":  { primary: "#0B2A6B", secondary: "#7A4D00", accent: "#FFB80C", tag: "COPA AMÉRICA", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/83.png" },
        "fifa.world":        { primary: "#0B1D3A", secondary: "#5C4A12", accent: "#E9C767", tag: "MUNDIAL", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/4.png" },
        "fifa.cwc":          { primary: "#0A1E96", secondary: "#0057B8", accent: "#FFD100", tag: "MUNDIAL DE CLUBES", logo: "https://a.espncdn.com/i/leaguelogos/soccer/500-dark/1932.png" }
    })

    readonly property string peruId: "211"

    property var matches: []          // todos los partidos normalizados
    property var peruMatch: null      // próximo/en curso partido de Perú
    property var peruToday: null      // solo si Perú juega HOY (pre o en vivo)
    property int liveCount: 0
    property bool loading: false
    property bool loadedOnce: false
    property string updatedAt: "--:--"
    property string lastError: ""

    signal peruMatchDetected()

    function refresh(): void {
        if (fetcher.running)
            return;
        if (!loadedOnce)
            loading = true;
        fetcher.running = true;
    }

    function _num(v): int {
        var n = parseInt(v);
        return isNaN(n) ? 0 : n;
    }

    function _sameDay(iso): bool {
        var d = new Date(iso);
        if (isNaN(d.getTime()))
            return false;
        var n = new Date();
        return d.getFullYear() === n.getFullYear() && d.getMonth() === n.getMonth()
                && d.getDate() === n.getDate();
    }

    // Solo resultados recientes (36 h) y próximos partidos (30 días); así no
    // aparecen finales de torneos de hace meses.
    function _relevant(m): bool {
        if (m.state === "in")
            return true;
        var t = new Date(m.date).getTime();
        if (isNaN(t))
            return false;
        var now = Date.now();
        return t >= now - 129600000 && t <= now + 2592000000;
    }

    // Un partido de ESPN -> objeto plano que entiende la interfaz.
    function _parse(ev, league): var {
        var comp = (ev.competitions && ev.competitions.length > 0) ? ev.competitions[0] : null;
        if (!comp || !comp.competitors)
            return null;

        var home = null, away = null;
        for (var i = 0; i < comp.competitors.length; i++) {
            var c = comp.competitors[i];
            if (c.homeAway === "home")
                home = c;
            else if (c.homeAway === "away")
                away = c;
        }
        if (!home || !away) {
            home = comp.competitors[0];
            away = comp.competitors[1];
        }
        if (!home || !away)
            return null;

        var st = (ev.status && ev.status.type) ? ev.status.type : {};
        var tip = comp.status || ev.status || {};
        var team = function (c) {
            var logos = c.team.logos || [];
            var logo = "";
            for (var li = 0; li < logos.length; li++) {
                var rel = logos[li].rel || [];
                if (rel.indexOf("dark") >= 0) {
                    logo = logos[li].href || "";
                    break;
                }
            }
            if (!logo)
                logo = c.team.logo || (logos.length > 0 ? (logos[0].href || "") : "");
            return {
                id: String(c.team.id),
                name: c.team.displayName || c.team.name || "",
                short: c.team.shortDisplayName || c.team.abbreviation || c.team.displayName || "",
                abbr: c.team.abbreviation || "",
                logo: logo
            };
        };

        return {
            id: String(ev.id),
            league: league.name,
            slug: league.slug,
            group: league.group,
            date: ev.date,
            state: (st.state === "in" || st.state === "post") ? st.state : "pre",
            detail: st.shortDetail || st.detail || "",
            clock: tip.displayClock || "",
            home: team(home),
            away: team(away),
            homeScore: (home.score === undefined || home.score === null) ? "" : String(home.score),
            awayScore: (away.score === undefined || away.score === null) ? "" : String(away.score),
            isPeru: String(home.team.id) === root.peruId || String(away.team.id) === root.peruId
        };
    }

    function _rebuild(raw): void {
        var out = [];
        for (var i = 0; i < root.leagues.length; i++) {
            var L = root.leagues[i];
            var leagueData = raw[L.slug];
            if (!leagueData || !leagueData.events)
                continue;
            for (var j = 0; j < leagueData.events.length; j++) {
                var m = root._parse(leagueData.events[j], L);
                if (m && root._relevant(m))
                    out.push(m);
            }
        }

        // en vivo primero, luego próximos, luego finalizados
        var rank = function (m) { return m.state === "in" ? 0 : (m.state === "pre" ? 1 : 2); };
        out.sort(function (a, b) {
            if (rank(a) !== rank(b))
                return rank(a) - rank(b);
            return new Date(a.date) - new Date(b.date);
        });

        root.matches = out;
        root.liveCount = out.filter(function (m) { return m.state === "in"; }).length;

        var peru = null;
        var peruToday = null;
        var nowMs = Date.now();
        for (var k = 0; k < out.length; k++) {
            var mm = out[k];
            if (!mm.isPeru)
                continue;
            var t = new Date(mm.date).getTime();
            var upcoming = (mm.state === "in") || (mm.state === "pre" && t >= nowMs - 7200000);
            if (upcoming) {
                if (!peru || (mm.state === "in" && peru.state !== "in") || (peru.state !== "in" && t < new Date(peru.date).getTime()))
                    peru = mm;
            }
            if (mm.state === "in" || (mm.state === "pre" && root._sameDay(mm.date)))
                peruToday = mm;
        }
        var changed = (peruToday !== null) && (root.peruToday === null || root.peruToday.id !== peruToday.id);
        root.peruMatch = peru;
        root.peruToday = peruToday;
        if (changed)
            root.peruMatchDetected();

        root.loadedOnce = true;
        root.loading = false;
        root.lastError = "";
        var d = new Date();
        root.updatedAt = Qt.formatDateTime(d, "HH:mm");
    }

    Process {
        id: fetcher
        command: ["bash", Quickshell.shellDir + "/scripts/fetch.sh"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.length === 0) {
                    root.loading = false;
                    root.lastError = "sin datos";
                    return;
                }
                try {
                    root._rebuild(JSON.parse(text));
                } catch (e) {
                    root.loading = false;
                    root.lastError = "respuesta inválida";
                    console.warn("[futbol] JSON inválido:", e);
                }
            }
        }
    }

    // 30 s con partidos en vivo, 5 min si no hay nada en juego
    Timer {
        interval: root.liveCount > 0 ? 30000 : 300000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
