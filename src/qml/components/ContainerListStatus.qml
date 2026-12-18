/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Item {
    id: status

    property bool isEmpty: true
    property bool isRefreshing: false
    property bool containerEngineAvailable: true

    property bool canCreateDirectly: false

    signal createRequested

    anchors.fill: parent

    Kirigami.PlaceholderMessage {
        anchors.centerIn: parent
        visible: !status.containerEngineAvailable && !status.isRefreshing
        icon.name: "emblem-warning"
        text: i18n("No container backend available")
        explanation: i18n("Kontainer needs either Podman or Docker for Distrobox, or a running Kapsule daemon.\nPlease install one of them and click 'Refresh' (or restart the application).")
    }

    Kirigami.PlaceholderMessage {
        anchors.centerIn: parent
        visible: status.containerEngineAvailable && status.isEmpty && !status.isRefreshing
        text: i18n("No containers found")
        helpfulAction: status.canCreateDirectly ? createAction : null

        Kirigami.Action {
            id: createAction
            text: i18n("Create Container")
            icon.name: "list-add"
            onTriggered: status.createRequested()
        }
    }

    Controls.BusyIndicator {
        anchors.centerIn: parent
        visible: status.isEmpty && status.isRefreshing && !loadingTimer.running
    }

    Timer {
        id: loadingTimer
        interval: 100
        repeat: false
    }

    Component.onCompleted: loadingTimer.start()
}
