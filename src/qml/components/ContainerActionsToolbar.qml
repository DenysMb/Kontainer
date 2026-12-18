/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ActionToolBar {
    id: toolbar

    property string backendId: ""
    property string containerName: ""
    property string containerImage: ""
    property string containerStatus: ""
    property string containerState: "unknown"
    property var supportedActions: []
    property bool isPending: false

    function supports(action) {
        return toolbar.supportedActions.indexOf(action) !== -1;
    }

    signal installPackageRequested(string containerName, string containerImage)
    signal manageApplicationsRequested(string containerName)
    signal manageBinariesRequested(string containerName)
    signal openTerminalRequested(string containerName)
    signal openFileManagerRequested(string containerName)
    signal viewLogsRequested(string containerName)
    signal upgradeContainerRequested(string containerName)
    signal cloneContainerRequested(string containerName)
    signal removeContainerRequested(string containerName)
    signal startContainerRequested(string containerName)
    signal stopContainerRequested(string containerName)
    signal rebootContainerRequested(string containerName)

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Kirigami.Units.smallSpacing
    alignment: Qt.AlignRight
    display: Controls.Button.IconOnly
    flat: false

    actions: [
        Kirigami.Action {
            readonly property bool isRunning: toolbar.containerState === "running"
            icon.name: isRunning ? "process-stop-symbolic" : "media-playback-start"
            text: isRunning ? i18n("Stop Container") : i18n("Start Container")
            enabled: !toolbar.isPending
            visible: isRunning ? toolbar.supports("stop") : toolbar.supports("start")
            onTriggered: {
                if (isRunning) {
                    toolbar.stopContainerRequested(toolbar.containerName);
                } else {
                    toolbar.startContainerRequested(toolbar.containerName);
                }
            }
        },
        Kirigami.Action {
            icon.name: "applications-all-symbolic"
            text: i18n("Manage Applications")
            visible: toolbar.supports("manageApplications")
            enabled: !toolbar.isPending
            onTriggered: toolbar.manageApplicationsRequested(toolbar.containerName)
        },
        Kirigami.Action {
            icon.name: "utilities-terminal-symbolic"
            text: i18n("Open Terminal")
            visible: toolbar.supports("terminal")
            enabled: !toolbar.isPending
            onTriggered: toolbar.openTerminalRequested(toolbar.containerName)
        },
        Kirigami.Action {
            text: i18n("More options")
            icon.name: "view-more-symbolic"
            enabled: !toolbar.isPending
            visible: toolbar.supports("installPackage") || toolbar.supports("manageBinaries") || toolbar.supports("restart") || toolbar.supports("upgrade") || toolbar.supports("clone") || toolbar.supports("remove") || toolbar.supports("viewLogs") || toolbar.supports("openFileManager")
            Kirigami.Action {
                icon.name: "utilities-log-viewer"
                text: i18n("View Logs")
                visible: toolbar.supports("viewLogs")
                enabled: !toolbar.isPending
                onTriggered: toolbar.viewLogsRequested(toolbar.containerName)
            }
            Kirigami.Action {
                icon.name: "document-open-folder"
                text: i18n("Open File Manager")
                visible: toolbar.supports("openFileManager")
                enabled: !toolbar.isPending
                onTriggered: toolbar.openFileManagerRequested(toolbar.containerName)
            }
            Kirigami.Action {
                icon.name: "package-x-generic"
                text: i18n("Install Package")
                visible: toolbar.supports("installPackage")
                enabled: !toolbar.isPending
                onTriggered: toolbar.installPackageRequested(toolbar.containerName, toolbar.containerImage)
            }
            Kirigami.Action {
                icon.name: "application-x-executable"
                text: i18n("Manage Binaries")
                visible: toolbar.supports("manageBinaries")
                enabled: !toolbar.isPending
                onTriggered: toolbar.manageBinariesRequested(toolbar.containerName)
            }
            Kirigami.Action {
                icon.name: "system-reboot"
                text: i18n("Reboot Container")
                visible: toolbar.supports("restart")
                enabled: !toolbar.isPending && (toolbar.backendId !== "kapsule" || toolbar.containerState === "running")
                onTriggered: toolbar.rebootContainerRequested(toolbar.containerName)
            }
            Kirigami.Action {
                icon.name: "system-software-update"
                text: i18n("Upgrade Container")
                visible: toolbar.supports("upgrade")
                enabled: !toolbar.isPending
                onTriggered: toolbar.upgradeContainerRequested(toolbar.containerName)
            }
            Kirigami.Action {
                icon.name: "edit-copy"
                text: i18n("Clone Container")
                visible: toolbar.supports("clone")
                enabled: !toolbar.isPending
                onTriggered: toolbar.cloneContainerRequested(toolbar.containerName)
            }
            Kirigami.Action {
                icon.name: "delete"
                text: i18n("Remove Container")
                visible: toolbar.supports("remove")
                enabled: !toolbar.isPending
                onTriggered: toolbar.removeContainerRequested(toolbar.containerName)
            }
        }
    ]
}
