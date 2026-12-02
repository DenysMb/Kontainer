/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
    SPDX-FileCopyrightText: 2025 Thomas Duckworth <tduck@filotimoproject.org>
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls

import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: removeDialog
    title: i18n("Remove container")
    padding: Kirigami.Units.largeSpacing
    standardButtons: runningKapsule ? Kirigami.Dialog.Ok : Kirigami.Dialog.Yes | Kirigami.Dialog.No

    property string containerName: ""
    property string backendId: "distrobox"
    property string containerState: "unknown"
    readonly property bool runningKapsule: backendId === "kapsule" && containerState === "running"
    property double inventoryRevision: 0
    required property var mainPage
    signal removeRequested(string backendId, string containerName)

    onAccepted: {
        if (containerName && !runningKapsule)
            removeRequested(backendId, containerName)
    }
    
    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        
        Kirigami.Heading {
            level: 4
            text: removeDialog.runningKapsule
                ? i18n("Container %1 is running", removeDialog.containerName)
                : removeDialog.backendId === "kapsule"
                ? i18n("Remove Kapsule container %1?", removeDialog.containerName)
                : i18n("Are you sure you want to remove %1?", removeDialog.containerName)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        
        Controls.Label {
            visible: removeDialog.backendId === "kapsule" && !removeDialog.runningKapsule
            text: i18n("Kapsule may list Incus instances created outside Kontainer. Verify this is the instance you intend to remove. Stop it before removing it.")
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }

        Controls.Label {
            visible: removeDialog.runningKapsule
            text: i18n("Stop the container before removing it.")
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }

        Controls.Label {
            visible: !removeDialog.runningKapsule
            text: i18n("This action cannot be undone.")
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }
    }
}
