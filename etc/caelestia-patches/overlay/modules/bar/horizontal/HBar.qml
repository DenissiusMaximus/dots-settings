pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.bar.components as BarComponents
import qs.modules.bar.popouts as BarPopouts

// Horizontal (top) variant of the bar. Uses the same `bar.entries` order as the
// vertical bar, laid out left -> right: entries before the first spacer are on the
// left, entries between spacers are centred, entries after the last spacer are on
// the right.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts
    required property bool fullscreen

    readonly property int hPadding: Tokens.padding.large
    readonly property int spacing: Tokens.spacing.medium

    readonly property var sections: {
        const entries = Config.bar.entries.values.filter(e => e.enabled);
        const first = entries.findIndex(e => e.id === "spacer");
        if (first < 0)
            return {
                left: entries,
                centre: [],
                right: []
            };
        let last = first;
        for (let i = entries.length - 1; i > first; i--)
            if (entries[i].id === "spacer") {
                last = i;
                break;
            }
        const notSpacer = e => e.id !== "spacer";
        return {
            left: entries.slice(0, first).filter(notSpacer),
            centre: entries.slice(first + 1, last).filter(notSpacer),
            right: entries.slice(last + 1).filter(notSpacer)
        };
    }

    // Room left for the centre section without overlapping the sides
    readonly property real centreSpace: Math.max(0, width - 2 * (Math.max(leftRow.implicitWidth, rightRow.implicitWidth) + hPadding + spacing * 2))

    function entries(): list<Item> {
        return [...leftRow.children, ...centreRow.children, ...rightRow.children].filter(c => (c as EntryLoader)?.entryId);
    }

    function entryAt(x: real): EntryLoader {
        for (const c of entries()) {
            const p = c.mapToItem(root, 0, 0);
            if (x >= p.x - spacing / 2 && x <= p.x + c.width + spacing / 2)
                return c as EntryLoader;
        }
        return null;
    }

    function closeTray(): void {
    }

    function checkPopout(x: real): void {
        const ch = entryAt(x);

        if (!ch || !ch.item) {
            popouts.hasCurrent = false;
            return;
        }

        const id = ch.entryId;

        if (id === "statusIcons" && Config.bar.popouts.statusIcons) {
            const icon = (ch.item as HStatusIcons).iconAt(ch.item.mapFromItem(root, x, 0).x);
            if (icon) {
                popouts.currentName = icon.name;
                popouts.currentCenter = Qt.binding(() => icon.mapToItem(root, icon.width / 2, 0).x);
                popouts.hasCurrent = true;
            } else {
                popouts.hasCurrent = false;
            }
        } else if (id === "tray" && Config.bar.popouts.tray) {
            const tray = ch.item as HTray;
            const index = tray.indexAt(tray.mapFromItem(root, x, 0).x);
            const trayItem = index >= 0 ? tray.items.itemAt(index) : null;
            if (trayItem) {
                popouts.currentName = `traymenu${index}`;
                popouts.currentCenter = Qt.binding(() => trayItem.mapToItem(root, trayItem.width / 2, 0).x);
                popouts.hasCurrent = true;
            } else {
                popouts.hasCurrent = false;
            }
        } else {
            // No hover popout for the active window here: the centre of the top bar
            // belongs to the dashboard, which opens on hover instead.
            popouts.hasCurrent = false;
        }
    }

    function handleWheel(x: real, angleDelta: point): void {
        const ch = entryAt(x);
        if (ch?.entryId === "workspaces" && Config.bar.scrollActions.workspaces) {
            const mon = Hypr.monitorFor(screen);
            const specialWs = mon?.lastIpcObject.specialWorkspace.name;
            if (specialWs?.length > 0)
                Hypr.dispatch(Hypr.usingLua ? `hl.dsp.workspace.toggle_special("${specialWs.slice(8)}")` : `togglespecialworkspace ${specialWs.slice(8)}`);
            else if (angleDelta.y < 0 || mon.activeWorkspace?.id > 1)
                Hypr.dispatch(Hypr.usingLua ? `hl.dsp.focus({ workspace = "r${angleDelta.y > 0 ? "-" : "+"}1" })` : `workspace r${angleDelta.y > 0 ? "-" : "+"}1`);
        } else if (x < width / 2 && Config.bar.scrollActions.volume) {
            // Volume scroll on left half
            if (angleDelta.y > 0)
                Audio.incrementVolume();
            else if (angleDelta.y < 0)
                Audio.decrementVolume();
        } else if (Config.bar.scrollActions.brightness) {
            // Brightness scroll on right half
            const monitor = Brightness.getMonitorForScreen(screen);
            if (angleDelta.y > 0)
                monitor.setBrightness(monitor.brightness + GlobalConfig.services.brightnessIncrement);
            else if (angleDelta.y < 0)
                monitor.setBrightness(monitor.brightness - GlobalConfig.services.brightnessIncrement);
        }
    }

    RowLayout {
        id: leftRow

        anchors.left: parent.left
        anchors.leftMargin: root.hPadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.spacing

        Repeater {
            model: ScriptModel {
                values: root.sections.left
            }

            EntryLoader {}
        }
    }

    RowLayout {
        id: centreRow

        anchors.centerIn: parent
        spacing: root.spacing

        Repeater {
            model: ScriptModel {
                values: root.sections.centre
            }

            EntryLoader {}
        }
    }

    RowLayout {
        id: rightRow

        anchors.right: parent.right
        anchors.rightMargin: root.hPadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.spacing

        Repeater {
            model: ScriptModel {
                values: root.sections.right
            }

            EntryLoader {}
        }
    }

    component EntryLoader: Loader {
        required property var modelData
        readonly property string entryId: modelData.id

        Layout.alignment: Qt.AlignVCenter
        asynchronous: false

        sourceComponent: {
            switch (entryId) {
            case "logo":
                return logoComp;
            case "workspaces":
                return workspacesComp;
            case "activeWindow":
                return activeWindowComp;
            case "tray":
                return trayComp;
            case "clock":
                return clockComp;
            case "statusIcons":
                return statusIconsComp;
            case "power":
                return powerComp;
            }
            return null;
        }
    }

    Component {
        id: logoComp

        BarComponents.OsIcon {
            objectName: "taskbarLogo"
        }
    }

    Component {
        id: workspacesComp

        HWorkspaces {
            objectName: "taskbarWorkspaces"
            screen: root.screen
            fullscreen: root.fullscreen
        }
    }

    Component {
        id: activeWindowComp

        HActiveWindow {
            objectName: "taskbarActiveWindow"
            bar: root
            maxWidth: root.sections.centre.some(e => e.id === "activeWindow") ? Math.min(Tokens.sizes.bar.innerWidth * 12, root.centreSpace) : Tokens.sizes.bar.innerWidth * 8
        }
    }

    Component {
        id: trayComp

        HTray {
            objectName: "taskbarTray"
        }
    }

    Component {
        id: clockComp

        HClock {
            objectName: "taskbarClock"
        }
    }

    Component {
        id: statusIconsComp

        HStatusIcons {
            objectName: "taskbarStatusIcons"
        }
    }

    Component {
        id: powerComp

        BarComponents.Power {
            objectName: "taskbarPowerButton"
            screenState: root.screenState
        }
    }
}
