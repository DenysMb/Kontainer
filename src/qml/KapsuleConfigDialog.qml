/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: configDialog

    title: i18n("Kapsule Configuration")
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 32
    standardButtons: Kirigami.Dialog.Close

    readonly property var configKeys: Object.keys(kapsuleManager.configValues || {}).sort()
    readonly property bool hasError: kapsuleManager.configError.length > 0
    property double observedGeneration: kapsuleManager.serviceGeneration

    onOpened: {
        observedGeneration = kapsuleManager.serviceGeneration;
        kapsuleManager.refreshConfig();
    }

    Connections {
        target: kapsuleManager
        function onDataChanged() {
            if (configDialog.opened && configDialog.observedGeneration !== kapsuleManager.serviceGeneration) {
                configDialog.observedGeneration = kapsuleManager.serviceGeneration;
                kapsuleManager.refreshConfig();
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing

        Controls.Label {
            objectName: "configLoadingLabel"
            Layout.fillWidth: true
            visible: kapsuleManager.configLoading
            text: i18n("Loading configuration…")
            wrapMode: Text.Wrap
        }

        Kirigami.InlineMessage {
            objectName: "configErrorMessage"
            Layout.fillWidth: true
            visible: !kapsuleManager.configLoading && configDialog.hasError
            type: Kirigami.MessageType.Error
            text: kapsuleManager.configError
        }

        Controls.Button {
            objectName: "configRetryButton"
            visible: !kapsuleManager.configLoading && configDialog.hasError
            text: i18n("Retry")
            icon.name: "view-refresh"
            onClicked: kapsuleManager.refreshConfig()
        }

        Controls.Label {
            objectName: "configEmptyLabel"
            Layout.fillWidth: true
            visible: !kapsuleManager.configLoading && !configDialog.hasError && configDialog.configKeys.length === 0
            text: i18n("No configuration found.")
            wrapMode: Text.Wrap
        }

        Repeater {
            model: !kapsuleManager.configLoading && !configDialog.hasError ? configDialog.configKeys : []

            delegate: ColumnLayout {
                required property string modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Controls.Label {
                    Layout.fillWidth: true
                    text: parent.modelData
                    textFormat: Text.PlainText
                    font.bold: true
                    wrapMode: Text.WrapAnywhere
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: String(kapsuleManager.configValues[parent.modelData])
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                }
            }
        }
    }
}
