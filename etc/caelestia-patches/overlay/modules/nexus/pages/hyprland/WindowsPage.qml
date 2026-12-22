import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.nexus.pages.hyprland

PageBase {
    id: root

    readonly property list<MenuItem> speedItems: [
        MenuItem {
            text: Tr.tr("Very fast")
            icon: "bolt"
            value: 0.5
        },
        MenuItem {
            text: Tr.tr("Fast")
            icon: "fast_forward"
            value: 0.75
        },
        MenuItem {
            text: Tr.tr("Normal")
            icon: "play_arrow"
            value: 1
        },
        MenuItem {
            text: Tr.tr("Slow")
            icon: "slow_motion_video"
            value: 1.5
        },
        MenuItem {
            text: Tr.tr("Very slow")
            icon: "hourglass_empty"
            value: 2
        }
    ]

    // The shell draws its own rounded frame around the windows: keep it concentric with them,
    // otherwise the two corners do not match
    function syncFrame(rounding: real, gap: real): void {
        GlobalConfig.border.rounding = Math.round(rounding + gap);
    }

    // Glass material of the current scheme (see decorations.lua), "default" for all other schemes
    readonly property string glass: Colours.scheme === "macos" && ["liquid", "frosted"].includes(Colours.flavour) ? Colours.flavour : "default"
    readonly property var terminalOpacity: ({ liquid: 0.6, frosted: 0.6, default: 0.75 })

    function setTerminalOpacity(value: real): void {
        HyprSettings.set(`glass.${root.glass}.terminalOpacity`, value);
        // After HyprSettings has written the file
        terminalTimer.restart();
    }

    resources: [
        Timer {
            id: terminalTimer

            interval: 900
            onTriggered: Quickshell.execDetached(["sh", "-c", "exec \"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/glass-terminal.sh\""])
        }
    ]

    title: Tr.tr("Windows & look")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Layout
        SectionHeader {
            first: true
            text: Tr.tr("Gaps & borders")
        }

        StepperRow {
            first: true
            label: Tr.tr("Gaps between windows")
            subtext: Tr.tr("Space between neighbouring windows (px)")
            value: HyprSettings.get("general.gapsIn", 2)
            from: 0
            to: 50
            onMoved: v => HyprSettings.set("general.gapsIn", Math.round(v))
        }

        StepperRow {
            label: Tr.tr("Gaps to screen edges")
            subtext: Tr.tr("Space between windows and the screen border (px)")
            value: HyprSettings.get("general.gapsOut", 4)
            from: 0
            to: 100
            onMoved: v => {
                HyprSettings.set("general.gapsOut", Math.round(v));
                root.syncFrame(HyprSettings.get("decoration.rounding", 10), v);
            }
        }

        StepperRow {
            label: Tr.tr("Border width")
            subtext: Tr.tr("Window border thickness (px)")
            value: HyprSettings.get("general.borderSize", 1)
            from: 0
            to: 10
            onMoved: v => HyprSettings.set("general.borderSize", Math.round(v))
        }

        ToggleRow {
            last: true
            text: Tr.tr("Resize by dragging borders")
            subtext: Tr.tr("Drag a window edge with the mouse to resize it")
            checked: HyprSettings.get("general.resizeOnBorder", true)
            onToggled: HyprSettings.set("general.resizeOnBorder", checked)
        }

        // Decoration
        SectionHeader {
            text: Tr.tr("Decoration")
        }

        StepperRow {
            first: true
            label: Tr.tr("Corner rounding")
            subtext: Tr.tr("Window corner radius (px)")
            value: HyprSettings.get("decoration.rounding", 10)
            from: 0
            to: 40
            onMoved: v => {
                HyprSettings.set("decoration.rounding", Math.round(v));
                root.syncFrame(v, HyprSettings.get("general.gapsOut", 4));
            }
        }

        StepperRow {
            label: Tr.tr("Active window opacity")
            subtext: Tr.tr("Opacity of the focused window (%)")
            value: Math.round(HyprSettings.get("decoration.activeOpacity", 0.95) * 100)
            from: 10
            to: 100
            stepSize: 5
            onMoved: v => HyprSettings.set("decoration.activeOpacity", Math.round(v) / 100)
        }

        StepperRow {
            label: Tr.tr("Inactive window opacity")
            subtext: Tr.tr("Opacity of unfocused windows (%)")
            value: Math.round(HyprSettings.get("decoration.inactiveOpacity", 0.85) * 100)
            from: 10
            to: 100
            stepSize: 5
            onMoved: v => HyprSettings.set("decoration.inactiveOpacity", Math.round(v) / 100)
        }

        StepperRow {
            last: true
            label: Tr.tr("Dim behind scratchpads")
            subtext: Tr.tr("How much the background darkens when a scratchpad is open (%)")
            value: Math.round(HyprSettings.get("decoration.dimSpecial", 0.3) * 100)
            from: 0
            to: 100
            stepSize: 5
            onMoved: v => HyprSettings.set("decoration.dimSpecial", Math.round(v) / 100)
        }

        // Blur
        SectionHeader {
            text: Tr.tr("Blur")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Blur")
            subtext: Tr.tr("Blur what is behind transparent windows")
            checked: HyprSettings.get("decoration.blur.enabled", true)
            onToggled: HyprSettings.set("decoration.blur.enabled", checked)
        }

        StepperRow {
            label: Tr.tr("Blur size")
            subtext: root.glass === "default" ? Tr.tr("Blur radius") : Tr.tr("Blur radius (this scheme uses the Glass settings below)")
            value: HyprSettings.get("decoration.blur.size", 5)
            from: 1
            to: 20
            onMoved: v => HyprSettings.set("decoration.blur.size", Math.round(v))
        }

        StepperRow {
            label: Tr.tr("Blur vibrancy")
            subtext: Tr.tr("How vivid the colours behind transparent surfaces are (%)")
            value: Math.round(HyprSettings.get("decoration.blur.vibrancy", 0.5) * 100)
            from: 0
            to: 100
            stepSize: 5
            onMoved: v => HyprSettings.set("decoration.blur.vibrancy", Math.round(v) / 100)
        }

        StepperRow {
            label: Tr.tr("Blur brightness")
            subtext: Tr.tr("Brightness of what shows through transparent surfaces (%)")
            value: Math.round(HyprSettings.get("decoration.blur.brightness", 0.95) * 100)
            from: 30
            to: 150
            stepSize: 5
            onMoved: v => HyprSettings.set("decoration.blur.brightness", Math.round(v) / 100)
        }

        StepperRow {
            last: true
            label: Tr.tr("Blur passes")
            subtext: Tr.tr("More passes look smoother but cost more GPU")
            value: HyprSettings.get("decoration.blur.passes", 4)
            from: 1
            to: 8
            onMoved: v => HyprSettings.set("decoration.blur.passes", Math.round(v))
        }

        // Glass (macos liquid / frosted schemes)
        SectionHeader {
            text: root.glass === "liquid" ? Tr.tr("Liquid glass") : root.glass === "frosted" ? Tr.tr("Frosted glass") : Tr.tr("Terminal")
        }

        StepperRow {
            visible: root.glass === "liquid"
            first: true
            label: Tr.tr("Refraction")
            subtext: Tr.tr("How strongly the background bends at the window edges (px)")
            value: HyprSettings.get("glass.liquid.refraction", 40)
            from: 0
            to: 48
            stepSize: 4
            onMoved: v => HyprSettings.set("glass.liquid.refraction", Math.round(v))
        }

        StepperRow {
            visible: root.glass === "liquid"
            label: Tr.tr("Edge width")
            subtext: Tr.tr("Width of the curved glass edge (px)")
            value: HyprSettings.get("glass.liquid.edge", 44)
            from: 4
            to: 128
            stepSize: 4
            onMoved: v => HyprSettings.set("glass.liquid.edge", Math.round(v))
        }

        StepperRow {
            visible: root.glass === "liquid"
            label: Tr.tr("Clarity")
            subtext: Tr.tr("How much of the sharp background shows through (%)")
            value: Math.round(HyprSettings.get("glass.liquid.clarity", 0.1) * 100)
            from: 0
            to: 100
            stepSize: 5
            onMoved: v => HyprSettings.set("glass.liquid.clarity", Math.round(v) / 100)
        }

        StepperRow {
            visible: root.glass === "liquid"
            label: Tr.tr("Colour fringes")
            subtext: Tr.tr("Rainbow split of the light at the edges (%)")
            value: Math.round(HyprSettings.get("glass.liquid.aberration", 0.12) * 100)
            from: 0
            to: 25
            stepSize: 1
            onMoved: v => HyprSettings.set("glass.liquid.aberration", Math.round(v) / 100)
        }

        StepperRow {
            visible: root.glass === "liquid"
            label: Tr.tr("Brightness")
            subtext: Tr.tr("Brightness behind the glass (%), lower is easier to read")
            value: Math.round(HyprSettings.get("glass.liquid.brightness", 0.65) * 100)
            from: 30
            to: 120
            stepSize: 5
            onMoved: v => HyprSettings.set("glass.liquid.brightness", Math.round(v) / 100)
        }

        StepperRow {
            visible: root.glass === "liquid"
            label: Tr.tr("Glass blur")
            subtext: Tr.tr("Blur radius behind the glass")
            value: HyprSettings.get("glass.liquid.blurSize", 4)
            from: 1
            to: 20
            stepSize: 1
            onMoved: v => HyprSettings.set("glass.liquid.blurSize", Math.round(v))
        }

        StepperRow {
            visible: root.glass === "frosted"
            first: true
            label: Tr.tr("Dimming")
            subtext: Tr.tr("How much the background is darkened (%)")
            value: Math.round(HyprSettings.get("glass.frosted.dim", 0.3) * 100)
            from: 0
            to: 80
            stepSize: 5
            onMoved: v => HyprSettings.set("glass.frosted.dim", Math.round(v) / 100)
        }

        StepperRow {
            visible: root.glass === "frosted"
            label: Tr.tr("Glass blur")
            subtext: Tr.tr("Blur radius behind the glass")
            value: HyprSettings.get("glass.frosted.blurSize", 9)
            from: 1
            to: 20
            stepSize: 1
            onMoved: v => HyprSettings.set("glass.frosted.blurSize", Math.round(v))
        }

        StepperRow {
            first: root.glass === "default"
            last: true
            label: Tr.tr("Terminal opacity")
            subtext: Tr.tr("Background of the terminal (%), remembered separately for each glass scheme")
            value: Math.round(HyprSettings.get(`glass.${root.glass}.terminalOpacity`, root.terminalOpacity[root.glass]) * 100)
            from: 10
            to: 100
            stepSize: 5
            onMoved: v => root.setTerminalOpacity(Math.round(v) / 100)
        }

        // Animations
        SectionHeader {
            text: Tr.tr("Animations")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Animations")
            subtext: Tr.tr("Animate windows, workspaces and scratchpads")
            checked: HyprSettings.get("animations.enabled", true)
            onToggled: HyprSettings.set("animations.enabled", checked)
        }

        ToggleRow {
            text: Tr.tr("Smoother frames on a slow GPU")
            subtext: Tr.tr("Buffers an extra frame under load, at the cost of slight latency")
            checked: HyprSettings.get("render.newScheduling", true)
            onToggled: HyprSettings.set("render.newScheduling", checked)
        }

        SelectRow {
            last: true
            label: Tr.tr("Animation speed")
            subtext: Tr.tr("Duration of window and workspace animations")
            menuItems: root.speedItems
            active: root.speedItems.find(i => i.value === HyprSettings.get("animations.speed", 1)) ?? root.speedItems[2]
            onSelected: item => HyprSettings.set("animations.speed", item.value)
        }

        // Power saver
        SectionHeader {
            text: Tr.tr("Power saver")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Light effects in power saver mode")
            subtext: Tr.tr("Opaque windows, no shadows and cheaper blur: smoother and easier on the battery")
            checked: HyprSettings.get("powerSaver.lightEffects", true)
            onToggled: HyprSettings.set("powerSaver.lightEffects", checked)
        }

        StepperRow {
            last: true
            label: Tr.tr("Brightness limit in power saver mode")
            subtext: Tr.tr("Restored when you leave power saver (%, 100 = no limit)")
            value: HyprSettings.get("powerSaver.maxBrightness", 35)
            from: 10
            to: 100
            stepSize: 5
            onMoved: v => HyprSettings.set("powerSaver.maxBrightness", Math.round(v))
        }

        // Floating memory
        SectionHeader {
            text: Tr.tr("Floating memory")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Remember every float / tile toggle")
            subtext: Tr.tr("Mouse, gestures and other shortcuts too, not only SUPER + H")
            checked: HyprSettings.get("windows.rememberFloat", true)
            onToggled: HyprSettings.set("windows.rememberFloat", checked)
        }

        ToggleRow {
            text: Tr.tr("Remember floating window size")
            subtext: Tr.tr("Apps reopen floating windows at their last size, also after a reboot")
            checked: HyprSettings.get("windows.rememberSize", true)
            onToggled: HyprSettings.set("windows.rememberSize", checked)
        }

        ToggleRow {
            last: true
            text: Tr.tr("Remember floating window position")
            subtext: Tr.tr("Apps reopen floating windows where they were, kept on screen")
            checked: HyprSettings.get("windows.rememberPosition", true)
            onToggled: HyprSettings.set("windows.rememberPosition", checked)
        }

        SectionHeader {
            text: Tr.tr("Remembered apps")
        }

        InfoRow {
            first: true
            last: Object.keys(HyprSettings.floatMemory).length === 0
            icon: "info"
            label: Tr.tr("SUPER + H toggles floating and remembers it per app")
            subtext: Object.keys(HyprSettings.floatMemory).length === 0 ? Tr.tr("No apps remembered yet") : Tr.tr("Click the switch to change, the bin to forget")
        }

        Repeater {
            model: Object.keys(HyprSettings.floatMemory).sort()

            EntryRow {
                required property string modelData
                required property int index

                last: index === Object.keys(HyprSettings.floatMemory).length - 1
                icon: HyprSettings.floatMemory[modelData] ? "picture_in_picture" : "grid_view"
                label: modelData
                subtext: HyprSettings.floatMemory[modelData] ? Tr.tr("Opens floating") : Tr.tr("Opens tiled")
                showSwitch: true
                checked: HyprSettings.floatMemory[modelData]
                onToggled: checked => HyprSettings.setFloatMemory(modelData, checked)
                onRemoved: HyprSettings.setFloatMemory(modelData, null)
            }
        }
    }
}
