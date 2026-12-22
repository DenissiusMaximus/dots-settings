pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

// Colour scheme picker (replaces the upstream "under construction" stub).
// Lists every scheme/flavour from `caelestia scheme list`, plus the M3 variant
// (used by the dynamic, wallpaper-based scheme) and light/dark mode.
PageBase {
    id: root

    property var schemes: [] // [{ name, flavour, colours }]
    property string variant

    readonly property list<MenuItem> variantItems: [
        MenuItem { text: Tr.trCtx("Tonal Spot", "M3 scheme variant name"); value: "tonalspot" },
        MenuItem { text: Tr.trCtx("Vibrant", "M3 scheme variant name"); value: "vibrant" },
        MenuItem { text: Tr.trCtx("Expressive", "M3 scheme variant name"); value: "expressive" },
        MenuItem { text: Tr.trCtx("Fidelity", "M3 scheme variant name"); value: "fidelity" },
        MenuItem { text: Tr.trCtx("Content", "M3 scheme variant name"); value: "content" },
        MenuItem { text: Tr.trCtx("Fruit Salad", "M3 scheme variant name"); value: "fruitsalad" },
        MenuItem { text: Tr.trCtx("Rainbow", "M3 scheme variant name"); value: "rainbow" },
        MenuItem { text: Tr.trCtx("Neutral", "M3 scheme variant name"); value: "neutral" },
        MenuItem { text: Tr.trCtx("Monochrome", "M3 scheme variant name"); value: "monochrome" }
    ]

    // Panel opacity that comes with each macos glass scheme; the rest use the shell's defaults
    readonly property var opacityPresets: ({
            "macos/graphite": { base: 0.75, layers: 0.3 },
            "macos/liquid": { base: 0.45, layers: 0.22 },
            "macos/frosted": { base: 0.6, layers: 0.25 }
        })
    readonly property var defaultOpacity: ({ base: 0.85, layers: 0.4 })

    // Swap the opacity preset together with the scheme; hand-tuned values are left alone
    function applyOpacity(name: string, flavour: string): void {
        const from = root.opacityPresets[`${Colours.scheme}/${Colours.flavour}`] ?? root.defaultOpacity;
        const preset = root.opacityPresets[`${name}/${flavour}`];
        const to = preset ?? root.defaultOpacity;
        const t = GlobalConfig.appearance.transparency;
        if (Math.abs(t.base - from.base) < 0.001 && Math.abs(t.layers - from.layers) < 0.001) {
            t.base = to.base;
            t.layers = to.layers;
        }
        if (preset)
            t.enabled = true;
    }

    function prettyName(name: string): string {
        if (name === "macos")
            return "macOS";
        if (name === "dynamic")
            return Tr.tr("Dynamic");
        return name.charAt(0).toUpperCase() + name.slice(1);
    }

    function setScheme(name: string, flavour: string): void {
        root.applyOpacity(name, flavour);
        Quickshell.execDetached(["caelestia", "scheme", "set", "--notify", "-n", name, "-f", flavour]);
    }

    title: Tr.tr("Colours")
    isSubPage: true

    resources: [
        Process {
            id: listProc

            running: true
            command: ["caelestia", "scheme", "list"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const data = JSON.parse(text);
                    const flat = [];
                    for (const [name, flavours] of Object.entries(data))
                        for (const [flavour, colours] of Object.entries(flavours))
                            flat.push({ name, flavour, colours });
                    // Dynamic first, the rest alphabetically
                    root.schemes = flat.sort((a, b) => {
                        if ((a.name === "dynamic") !== (b.name === "dynamic"))
                            return a.name === "dynamic" ? -1 : 1;
                        return (a.name + a.flavour).localeCompare(b.name + b.flavour);
                    });
                }
            }
        },
        // Track the variant (not exposed by the Colours service) and refresh the
        // previews when the mode changes (the list shows colours for the current mode)
        FileView {
            path: `${Paths.state}/scheme.json`
            watchChanges: true
            onFileChanged: reload()
            onLoaded: {
                try {
                    const s = JSON.parse(text());
                    if (s.variant !== root.variant && root.variant && s.name === "dynamic")
                        listProc.running = true;
                    root.variant = s.variant;
                } catch (e) {}
            }
        },
        Connections {
            target: Colours

            function onCurrentLightChanged(): void {
                listProc.running = true;
            }
        }
    ]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("Appearance")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Dark theme")
            subtext: Tr.tr("Current scheme: %1 %2").arg(root.prettyName(Colours.scheme)).arg(Colours.flavour)
            checked: !Colours.light
            onToggled: Colours.setMode(checked ? "dark" : "light")
        }

        SelectRow {
            last: true
            label: Tr.tr("Variant")
            subtext: Colours.scheme === "dynamic" ? Tr.tr("How colours are generated from the wallpaper") : Tr.tr("Only affects the Dynamic scheme")
            menuItems: root.variantItems
            active: root.variantItems.find(i => i.value === root.variant) ?? root.variantItems[0]
            onSelected: item => Quickshell.execDetached(["caelestia", "scheme", "set", "--notify", "-v", item.value])
        }

        SectionHeader {
            text: Tr.tr("Panel transparency")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Transparency")
            subtext: Tr.tr("See-through side bar, dashboard and other panels")
            checked: Colours.transparency.enabled
            onToggled: GlobalConfig.appearance.transparency.enabled = checked
        }

        StepperRow {
            label: Tr.tr("Panel opacity")
            subtext: Tr.tr("Background of the bar and panels (%), lower is more see-through")
            value: Math.round(GlobalConfig.appearance.transparency.base * 100)
            from: 20
            to: 100
            stepSize: 5
            onMoved: v => GlobalConfig.appearance.transparency.base = Math.round(v) / 100
        }

        StepperRow {
            last: true
            label: Tr.tr("Card opacity")
            subtext: Tr.tr("Cards and buttons inside the panels (%)")
            value: Math.round(GlobalConfig.appearance.transparency.layers * 100)
            from: 10
            to: 100
            stepSize: 5
            onMoved: v => GlobalConfig.appearance.transparency.layers = Math.round(v) / 100
        }

        SectionHeader {
            text: Tr.tr("Schemes")
        }

        GridLayout {
            id: grid

            Layout.fillWidth: true
            columns: Math.max(2, Math.floor(width / 200))
            columnSpacing: Tokens.spacing.small
            rowSpacing: Tokens.spacing.small

            Repeater {
                model: root.schemes

                StyledRect {
                    id: card

                    required property var modelData
                    readonly property var c: modelData.colours
                    readonly property bool current: modelData.name === Colours.scheme && modelData.flavour === Colours.flavour

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: cardLayout.implicitHeight + Tokens.padding.large * 2

                    radius: Tokens.rounding.large
                    color: current ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainer

                    StateLayer {
                        onClicked: root.setScheme(card.modelData.name, card.modelData.flavour)
                    }

                    ColumnLayout {
                        id: cardLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.small

                        // Preview: background strip with primary/secondary/tertiary dots
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: Tokens.rounding.medium
                            color: `#${card.c.background ?? "000000"}`
                            border.width: 1
                            border.color: `#${card.c.outlineVariant ?? "444444"}`

                            Row {
                                anchors.centerIn: parent
                                spacing: 6

                                Repeater {
                                    model: ["primary", "secondary", "tertiary", "surfaceContainerHighest"]

                                    Rectangle {
                                        required property string modelData

                                        width: 18
                                        height: 18
                                        radius: 9
                                        color: `#${card.c[modelData] ?? "888888"}`
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: root.prettyName(card.modelData.name)
                                    color: card.current ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                    font: Tokens.font.body.small
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: card.modelData.flavour
                                    color: card.current ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3outline
                                    font: Tokens.font.label.small
                                    elide: Text.ElideRight
                                }
                            }

                            MaterialIcon {
                                visible: card.current
                                text: "check_circle"
                                color: Colours.palette.m3primary
                                fontStyle: Tokens.font.icon.medium
                            }
                        }
                    }
                }
            }
        }
    }
}
