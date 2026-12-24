pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import M3Shapes
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

// One workspace cell of the horizontal bar: indicator (shape/text/icon) followed by
// the icons of its windows.
Item {
    id: root

    required property int ws
    required property int activeWsId
    required property HyprlandMonitor monitor

    readonly property int displayType: Config.bar.workspaces.displayType
    readonly property bool showWindows: Config.bar.workspaces.showWindows
    readonly property list<HyprlandToplevel> toplevels: Hypr.toplevelsForWs(ws, GlobalConfig.bar.workspaces.ignoredTags)
    readonly property bool isOccupied: toplevels.length > 0
    readonly property bool hasWindows: isOccupied && showWindows && Config.bar.workspaces.maxWindowIcons > 0
    readonly property bool focused: activeWsId === ws
    readonly property list<int> focusedShapeList: [MaterialShape.Slanted, MaterialShape.Oval, MaterialShape.Pill, MaterialShape.Triangle, MaterialShape.Arrow, MaterialShape.Diamond, MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.VerySunny, MaterialShape.Sunny, MaterialShape.Cookie4Sided, MaterialShape.Cookie6Sided, MaterialShape.Cookie7Sided, MaterialShape.Cookie9Sided, MaterialShape.Cookie12Sided, MaterialShape.Clover4Leaf, MaterialShape.SoftBurst, MaterialShape.Ghostish]
    readonly property real cellSize: Tokens.sizes.bar.innerWidth - Tokens.padding.extraSmall * 2

    readonly property bool onOtherMonitor: {
        if (Config.bar.workspaces.perMonitor)
            return false;
        const mon = Hypr.workspaces.values.find(w => Hypr.wsId(w) === ws)?.monitor;
        return mon && mon !== monitor;
    }
    readonly property color fgColour: {
        if (onOtherMonitor)
            return Colours.palette.m3outlineVariant;
        if (focused && Config.bar.workspaces.activeIndicator)
            return Colours.palette.m3onPrimary;
        if (focused || isOccupied || Config.bar.workspaces.occupiedBg)
            return Colours.palette.m3onSurface;
        return Colours.layer(Colours.palette.m3outlineVariant, 2);
    }
    readonly property color winColour: {
        if (onOtherMonitor)
            return Colours.palette.m3outlineVariant;
        if (focused && Config.bar.workspaces.activeIndicator)
            return Qt.alpha(Colours.palette.m3onPrimary, 0.85);
        return Colours.palette.m3onSurfaceVariant;
    }

    function updateShape(): void {
        const shape = indicator.item as MaterialShape;
        if (!shape)
            return;

        if (focused)
            shape.shape = focusedShapeList[Math.floor(Math.random() * focusedShapeList.length)];
        else
            shape.shape = Qt.binding(() => isOccupied ? MaterialShape.Square : MaterialShape.Circle);
    }

    onFocusedChanged: updateShape()
    Component.onCompleted: updateShape()

    implicitHeight: cellSize
    implicitWidth: row.implicitWidth + (hasWindows ? Tokens.padding.small : 0)

    Behavior on implicitWidth {
        Anim {}
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        x: 0
        spacing: 0

        Loader {
            id: indicator

            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(root.cellSize, item?.implicitWidth ?? 0)
            height: root.cellSize

            sourceComponent: {
                if (root.displayType === BarWorkspaceDisplay.Icons)
                    return iconLoaderComponent;
                if (root.displayType === BarWorkspaceDisplay.Text)
                    return textComponent;
                return shapeComponent;
            }

            onItemChanged: root.updateShape()
        }

        Repeater {
            model: ScriptModel {
                values: {
                    if (!root.hasWindows)
                        return [];
                    const maxIcons = root.Config.bar.workspaces.maxWindowIcons;
                    return maxIcons > 0 ? root.toplevels.slice(0, maxIcons) : root.toplevels;
                }
            }

            MaterialIcon {
                required property var modelData

                anchors.verticalCenter: parent?.verticalCenter
                grade: 0
                text: Icons.getAppCategoryIcon(modelData.lastIpcObject.class, "terminal")
                color: root.winColour

                opacity: 0
                scale: 0.6
                Component.onCompleted: {
                    opacity = 1;
                    scale = 1;
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on scale {
                    Anim {}
                }

                Behavior on color {
                    CAnim {}
                }
            }
        }
    }

    Component {
        id: shapeComponent

        MaterialShape {
            implicitSize: root.cellSize

            color: root.fgColour
            scale: root.focused ? 0.55 : root.isOccupied ? 1 / 3 : 1 / 4

            animationEasing: Tokens.anim.expressiveDefaultSpatial
            animationDuration: Tokens.anim.durations.expressiveDefaultSpatial * Tokens.anim.durations.scale

            Behavior on color {
                CAnim {}
            }

            Behavior on scale {
                Anim {}
            }
        }
    }

    Component {
        id: textComponent

        Item {
            implicitWidth: label.implicitWidth + Tokens.padding.small * 2

            StyledText {
                id: label

                anchors.centerIn: parent
                animate: true
                text: {
                    if (root.focused && Config.bar.workspaces.activeLabel)
                        return Config.bar.workspaces.activeLabel;
                    if ((root.focused || root.isOccupied) && Config.bar.workspaces.occupiedLabel)
                        return Config.bar.workspaces.occupiedLabel;
                    if (Config.bar.workspaces.label)
                        return Config.bar.workspaces.label;

                    const ws = Hypr.workspaces.values.find(w => Hypr.wsId(w) === root.ws);
                    const slotName = root.ws < 0 ? Hypr.specialWsName(root.ws) : "";
                    const wsName = ws && ws.name != root.ws ? Hypr.trimWsName(ws.name)[0] : (slotName ? Hypr.trimWsName(slotName)[0] : root.ws);

                    const capitalisation = Config.bar.workspaces.capitalisation;
                    if (capitalisation === BarWorkspaceCapitalisation.Upper)
                        return String(wsName).toUpperCase();
                    else if (capitalisation === BarWorkspaceCapitalisation.Lower)
                        return String(wsName).toLowerCase();
                    return wsName;
                }
                color: root.fgColour
                font.family: Tokens.font.workspaces
            }
        }
    }

    Component {
        id: iconLoaderComponent

        Item {
            id: iconItem

            readonly property HyprlandWorkspace wsObj: Hypr.workspaces.values.find(w => Hypr.wsId(w) === root.ws) ?? null
            readonly property string wsName: wsObj?.name ?? (root.ws < 0 ? Hypr.specialWsName(root.ws) : "")
            readonly property string icon: Icons.matchIconRuleList(Hypr.trimWsName(wsName), GlobalConfig.bar.workspaces.workspaceIcons)

            implicitWidth: icon ? root.cellSize : textLoader.implicitWidth

            MaterialIcon {
                anchors.centerIn: parent
                visible: !!iconItem.icon
                fill: 1
                grade: 25
                text: iconItem.icon
                color: root.fgColour
            }

            Loader {
                id: textLoader

                anchors.fill: parent
                active: !iconItem.icon
                sourceComponent: textComponent
            }
        }
    }
}
