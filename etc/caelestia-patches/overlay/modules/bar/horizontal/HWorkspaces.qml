pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Caelestia
import Caelestia.Config
import qs.components
import qs.services

StyledClippingRect {
    id: root

    required property ShellScreen screen
    required property bool fullscreen

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property bool onSpecial: (monitor?.lastIpcObject.specialWorkspace?.name ?? "") !== ""
    readonly property int activeWsId: monitor?.activeWorkspace?.id ?? 1
    readonly property int shown: Math.max(1, Config.bar.workspaces.shown)

    readonly property var wsIds: {
        if (Config.bar.workspaces.showUnoccupied) {
            const offset = Math.floor((activeWsId - 1) / shown) * shown;
            return Array.from({
                length: shown
            }, (_, i) => offset + i + 1);
        }

        const allMonitors = !Config.bar.workspaces.perMonitor;
        const ignoredTags = GlobalConfig.bar.workspaces.ignoredTags;
        const workspaces = Hypr.workspaces.values.filter(w => w.id > 0 && (allMonitors || w.monitor === root.monitor) && (w.id === activeWsId || w.toplevels.values.some(t => !Hypr.isToplevelIgnored(t, ignoredTags))));
        const currentIdx = workspaces.findIndex(w => w.id === activeWsId);
        if (currentIdx < 0)
            return [];

        const end = CUtils.clamp(currentIdx + 1, Math.min(shown, workspaces.length), workspaces.length);
        const start = Math.max(0, end - shown);

        return workspaces.slice(start, end).map(w => w.id);
    }

    readonly property int activeSpecialId: Hypr.specialWsId(monitor?.lastIpcObject.specialWorkspace?.name ?? "")
    readonly property var specialIds: {
        const allMonitors = !Config.bar.workspaces.perMonitor;
        const ids = [];
        for (let n = 1; n <= shown; n++)
            ids.push(Hypr.specialWsId(Hypr.specialSlotName(n)));
        if (activeSpecialId !== 0 && !ids.includes(activeSpecialId))
            ids.push(activeSpecialId);
        for (const w of Hypr.workspaces.values) {
            if (!w.name.startsWith("special:") || !(allMonitors || w.monitor === root.monitor))
                continue;
            const id = Hypr.wsId(w);
            if (!ids.includes(id))
                ids.push(id);
        }
        return ids;
    }

    property real blur: onSpecial ? 1 : 0

    implicitHeight: Tokens.sizes.bar.innerWidth
    implicitWidth: Math.max(onSpecial ? special.implicitWidth : normal.implicitWidth, implicitHeight) + Tokens.padding.extraSmall * 2

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.full

    Behavior on implicitWidth {
        Anim {}
    }

    Behavior on blur {
        Anim {
            type: Anim.StandardSmall
        }
    }

    WsRow {
        id: normal

        ids: root.wsIds
        activeId: root.activeWsId

        visible: !root.fullscreen && opacity > 0
        opacity: root.onSpecial ? 0.4 : 1
        scale: root.onSpecial ? 0.85 : 1

        layer.enabled: root.blur > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: root.blur
            blurMax: 32
        }

        onClicked: ws => {
            if (Hypr.activeWsId !== ws)
                Hypr.focusWorkspace(ws);
            else
                Hypr.toggleSpecial("special");
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }
    }

    StyledRect {
        anchors.fill: parent
        radius: Tokens.rounding.full
        color: Qt.alpha(Colours.palette.m3scrim, Colours.light ? 0 : 0.2)
        opacity: root.onSpecial ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    WsRow {
        id: special

        ids: root.specialIds
        activeId: root.activeSpecialId

        visible: opacity > 0
        opacity: root.onSpecial ? 1 : 0
        scale: root.onSpecial ? 1 : 0.6

        onClicked: ws => {
            const name = Hypr.specialWsName(ws);
            if (name)
                Hypr.toggleSpecial(name.slice(8));
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }
    }

    // A row of workspaces with a sliding, stretchy active indicator behind it
    component WsRow: Item {
        id: wsRow

        required property var ids
        required property int activeId
        readonly property Item activeItem: {
            repeater.count;
            for (let i = 0; i < repeater.count; i++) {
                const it = repeater.itemAt(i) as HWorkspace;
                if (it?.ws === activeId)
                    return it;
            }
            return null;
        }

        signal clicked(ws: int)

        anchors.verticalCenter: parent.verticalCenter
        x: Tokens.padding.extraSmall
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight

        StyledRect {
            id: indicator

            property real start
            property real end

            function runAnim(): void {
                const it = wsRow.activeItem;
                if (!it)
                    return;
                const newStart = it.x;
                const newEnd = it.x + it.implicitWidth;
                const goingLeft = newStart < start;
                const leading = Tokens.anim.durations.expressiveDefaultSpatial;
                const trailing = leading * (Config.bar.workspaces.activeTrail ? 1.5 : 1);
                startAnim.stop();
                endAnim.stop();
                startAnim.to = newStart;
                endAnim.to = newEnd;
                startAnim.duration = goingLeft ? leading : trailing;
                endAnim.duration = goingLeft ? trailing : leading;
                startAnim.start();
                endAnim.start();
            }

            visible: Config.bar.workspaces.activeIndicator && !!wsRow.activeItem
            anchors.verticalCenter: parent.verticalCenter
            x: start
            implicitWidth: Math.max(0, end - start)
            implicitHeight: row.implicitHeight
            radius: Tokens.rounding.full
            color: Colours.palette.m3primary

            Component.onCompleted: runAnim()

            Anim on start {
                id: startAnim
            }

            Anim on end {
                id: endAnim
            }

            Connections {
                function onActiveItemChanged(): void {
                    indicator.runAnim();
                }

                target: wsRow
            }

            Connections {
                function onXChanged(): void {
                    indicator.runAnim();
                }

                function onImplicitWidthChanged(): void {
                    indicator.runAnim();
                }

                target: wsRow.activeItem
            }
        }

        Row {
            id: row

            spacing: Tokens.spacing.extraSmall

            move: Transition {
                Anim {
                    properties: "x"
                }
            }

            add: Transition {
                Anim {
                    properties: "opacity,scale"
                    from: 0
                    to: 1
                }
            }

            Repeater {
                id: repeater

                model: ScriptModel {
                    values: wsRow.ids
                }

                HWorkspace {
                    required property int modelData

                    ws: modelData
                    activeWsId: wsRow.activeId
                    monitor: root.monitor
                }
            }
        }

        MouseArea {
            anchors.fill: row
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
                const it = row.childAt(event.x, event.y) as HWorkspace;
                if (it)
                    wsRow.clicked(it.ws);
            }
        }
    }
}
