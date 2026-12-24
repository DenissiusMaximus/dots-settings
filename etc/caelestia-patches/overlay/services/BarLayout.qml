pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Where the bar lives: "left" (vertical, upstream default) or "top" (horizontal).
// Stored separately from shell.json (whose schema is fixed by the C++ config plugin)
// in ~/.config/caelestia/bar-layout.json. Edited from Nexus -> Panels -> Taskbar.
Singleton {
    id: root

    readonly property bool vertical: adapter.position !== "top"
    readonly property bool horizontal: !vertical
    property alias position: adapter.position

    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/caelestia/bar-layout.json`
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter

            property string position: "left"
        }
    }
}
