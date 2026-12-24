pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.bar.components as BarComponents

StyledRect {
    id: root

    readonly property alias items: items
    readonly property int padding: Config.bar.tray.background ? Tokens.padding.medium : Tokens.padding.extraSmall

    function indexAt(x: real): int {
        for (let i = 0; i < items.count; i++) {
            const it = items.itemAt(i);
            if (!it)
                continue;
            const p = it.mapToItem(root, 0, 0);
            if (x >= p.x - row.spacing / 2 && x <= p.x + it.width + row.spacing / 2)
                return i;
        }
        return -1;
    }

    clip: true
    visible: items.count > 0

    implicitHeight: Tokens.sizes.bar.innerWidth
    implicitWidth: items.count > 0 ? row.implicitWidth + padding * 2 : 0

    color: Qt.alpha(Colours.tPalette.m3surfaceContainer, (Config.bar.tray.background && items.count > 0) ? Colours.tPalette.m3surfaceContainer.a : 0)
    radius: Tokens.rounding.full

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        x: root.padding
        spacing: Tokens.spacing.medium

        add: Transition {
            Anim {
                properties: "scale"
                from: 0
                to: 1
                easing: Tokens.anim.standardDecel
            }
        }

        move: Transition {
            Anim {
                properties: "scale"
                to: 1
                easing: Tokens.anim.standardDecel
            }
            Anim {
                properties: "x,y"
            }
        }

        Repeater {
            id: items

            model: ScriptModel {
                values: SystemTray.items.values.filter(i => i.status !== Status.Passive && !GlobalConfig.bar.tray.hiddenIcons.includes(i.id))
            }

            BarComponents.TrayItem {}
        }
    }

    Behavior on implicitWidth {
        Anim {}
    }
}
