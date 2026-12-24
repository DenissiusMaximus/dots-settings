pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

StyledRect {
    id: root

    readonly property color colour: Colours.palette.m3tertiary
    readonly property int padding: Config.bar.clock.background ? Tokens.padding.large : Tokens.padding.extraSmall

    implicitHeight: Tokens.sizes.bar.innerWidth
    implicitWidth: layout.implicitWidth + padding * 2

    color: Qt.alpha(Colours.tPalette.m3surfaceContainer, Config.bar.clock.background ? Colours.tPalette.m3surfaceContainer.a : 0)
    radius: Tokens.rounding.full

    RowLayout {
        id: layout

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        MaterialIcon {
            visible: Config.bar.clock.showIcon
            text: "calendar_month"
            color: root.colour
        }

        StyledText {
            visible: Config.bar.clock.showDate
            text: Time.format("ddd d MMM")
            font: Tokens.font.body.builders.small.scale(1.05).build()
            color: Colours.palette.m3onSurfaceVariant
        }

        StyledRect {
            visible: Config.bar.clock.showDate
            implicitWidth: 4
            implicitHeight: 4
            radius: 2
            color: Colours.palette.m3outline
        }

        StyledText {
            text: Time.format(`${Units.twelveHourClock ? "h" : "HH"}:mm${Config.bar.clock.showSeconds ? ":ss" : ""}${Units.twelveHourClock ? " ap" : ""}`)
            font: Tokens.font.body.builders.small.scale(1.15).weight(Font.DemiBold).build()
            color: root.colour
        }
    }
}
