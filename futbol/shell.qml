//@ pragma UseQApplication
//@ pragma ShellId futbol
// Marcadores de fútbol en vivo + aviso animado cuando juega Perú.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool panelOpen: false
    property bool introOpen: false
    property bool introShown: false

    // datos de ejemplo para probar la animación con `ipc call futbol intro`
    readonly property var demoMatch: ({
        date: new Date().toISOString(),
        league: "Eliminatorias CONMEBOL",
        state: "pre",
        home: { id: "211", name: "Perú", short: "Perú", logo: "" },
        away: { id: "202", name: "Argentina", short: "Argentina", logo: "" },
        isPeru: true
    })

    Data {
        id: data
        onPeruMatchDetected: {
            if (!root.introShown) {
                root.introShown = true;
                root.introOpen = true;
            }
        }
    }

    Reminders {
        id: reminders
    }

    Panel {
        id: panel
        scores: data
        reminders: reminders
        open: root.panelOpen
        onCloseRequested: root.panelOpen = false
        onReadyToShow: root.panelOpen = true
    }

    Intro {
        id: intro
        matchInfo: data.peruMatch ? data.peruMatch : root.demoMatch
        open: root.introOpen
        onDismissed: root.introOpen = false
    }

    IpcHandler {
        target: "futbol"

        function toggle(): void {
            if (root.panelOpen)
                root.panelOpen = false;
            else
                panel.requestOpen();
        }
        function open(): void {
            panel.requestOpen();
        }
        function close(): void {
            root.panelOpen = false;
        }
        function refresh(): void {
            data.refresh();
        }
        // prueba de la animación sin esperar a que juegue Perú
        function intro(): void {
            root.introOpen = true;
        }
        function closeIntro(): void {
            root.introOpen = false;
        }
        // utilidades para probar sin ratón
        function detail(index: int): void {
            panel.openDetailAt(index);
        }
        function detailId(id: string): void {
            panel.openDetailById(id);
        }
        function tab(key: string): void {
            panel.selected = null;
            panel.leagueSel = null;
            panel.teamSel = null;
            panel.tab = key;
        }
        function back(): void {
            if (panel.selected)
                panel.selected = null;
            else if (panel.teamSel)
                panel.teamSel = null;
            else if (panel.leagueSel)
                panel.leagueSel = null;
        }
        function team(slug: string, id: string): void {
            panel.openTeam({ slug: slug, id: String(id), name: "" });
        }
        function league(slug: string): void {
            panel.openLeagueBySlug(slug);
        }
        function testGoal(): void {
            panel.testGoal();
        }
        function detailTab(key: string): void {
            panel.setDetailTab(key);
        }
        function remind(id: string): void {
            panel.toggleReminderById(id);
        }
        function reminderTest(): void {
            reminders.demo();
        }
        function remindersList(): string {
            return JSON.stringify(reminders.items);
        }
        function state(): string {
            return (root.panelOpen ? "abierto" : "cerrado")
                   + " selected=" + (panel.selected ? panel.selected.id : "ninguno")
                   + " equipo=" + (panel.teamSel ? panel.teamSel.id : "ninguno")
                   + " liga=" + (panel.leagueSel ? panel.leagueSel.slug : "ninguna")
                   + " tab=" + panel.tab
                   + " recordatorios=" + reminders.count;
        }
    }
}
