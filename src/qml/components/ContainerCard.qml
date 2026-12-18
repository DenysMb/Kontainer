/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.AbstractCard {
    id: card

    property var container: ({})
    property bool fallbackToDistroColors: false
    property bool showContainerStatus: false
    property bool isPending: false
    property var stats: null
    property var storage: null
    property bool storagePending: false
    property var supportedActions: []

    readonly property string backendLabel: card.container.backend === "kapsule" ? i18n("Kapsule") : i18n("Distrobox")

    function supports(action) {
        return card.supportedActions.indexOf(action) !== -1;
    }

    component StatusMetric: Row {
        property alias label: metricLabel.text
        property alias value: metricValue.text

        Controls.Label {
            id: metricLabel
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            font.bold: true
            opacity: 0.7
        }

        Controls.Label {
            id: metricValue
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            opacity: 0.7
        }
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

    contentItem: Item {
        implicitHeight: cardContent.implicitHeight
        
        RowLayout {
            id: cardContent
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing

            ContainerBadge {
                fallbackToDistroColors: card.fallbackToDistroColors
                containerName: card.container.name || ""
                containerImage: card.container.image || ""
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: Kirigami.Units.smallSpacing

                ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Layout.maximumWidth: implicitWidth

                    Controls.Label {
                        text: card.container.name ? card.container.name.charAt(0).toUpperCase() + card.container.name.slice(1) : ""
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
                        font.bold: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Controls.Label {
                            text: card.container.image || ""
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.7
                        }

                        Controls.Label {
                            text: card.backendLabel
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.6
                        }
                    }

                    ContainerStatusBadge {
                        id: statusBadge
                        visible: card.container.backend === "distrobox" && (card.supports("start") || card.supports("stop"))
                        status: card.container.status || ""
                        onToggleRequested: {
                            if (statusBadge.isRunning && card.supports("stop")) {
                                card.stopContainerRequested(card.container.name || "");
                            } else if (!statusBadge.isRunning && card.supports("start")) {
                                card.startContainerRequested(card.container.name || "");
                            }
                        }
                    }

                    Flow {
                        visible: card.showContainerStatus && card.supports("stats")
                        Layout.fillWidth: true
                        Layout.preferredWidth: cpuMetric.implicitWidth + ramMetric.implicitWidth + spacing
                            + (diskMetric.visible ? diskMetric.implicitWidth + spacing : 0)
                        spacing: Kirigami.Units.smallSpacing * 2

                        StatusMetric {
                            id: cpuMetric
                            label: i18n("CPU: ")
                            value: card.stats ? card.stats.cpuPercent : "---"
                        }

                        StatusMetric {
                            id: ramMetric
                            label: i18n("RAM: ")
                            value: card.stats ? card.stats.memUsage : "---"
                        }

                        StatusMetric {
                            id: diskMetric
                            visible: card.storagePending || card.storage !== null
                            label: i18nc("@info:status Writable layer plus any custom home", "Disk: ")
                            value: card.storagePending ? "---" : (card.storage?.writable || i18nc("@info:status Disk measurement", "unavailable"))
                        }
                    }

                    Controls.Label {
                        visible: card.showContainerStatus && card.supports("stats") && !!card.storage?.total
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: i18nc("@info:status %1 is the total disk size", "Including base image: %1", card.storage?.total ?? "")
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        opacity: 0.7
                    }

                    Flow {
                        visible: card.showContainerStatus && card.supports("stats") && !!card.stats
                        Layout.fillWidth: true
                        Layout.preferredWidth: netMetric.implicitWidth + diskIoMetric.implicitWidth + pidsMetric.implicitWidth + spacing * 2
                        spacing: Kirigami.Units.smallSpacing * 2

                        StatusMetric {
                            id: netMetric
                            label: i18n("NET: ")
                            value: (card.stats?.netIo ?? "").replace(/ /g, "")
                        }

                        StatusMetric {
                            id: diskIoMetric
                            label: i18n("Disk I/O: ")
                            value: (card.stats?.blockIo ?? "").replace(/ /g, "")
                        }

                        StatusMetric {
                            id: pidsMetric
                            label: i18n("PIDS: ")
                            value: card.stats?.pids ?? ""
                        }
                    }
                }

                ContainerActionsToolbar {
                    backendId: card.container.backend || ""
                    containerName: card.container.name || ""
                    containerImage: card.container.image || ""
                    containerStatus: card.container.status || ""
                    containerState: card.container.state || "unknown"
                    supportedActions: card.supportedActions
                    isPending: card.isPending
                    onInstallPackageRequested: function(containerName, containerImage) {
                        card.installPackageRequested(containerName, containerImage)
                    }
                    onManageApplicationsRequested: function(containerName) {
                        card.manageApplicationsRequested(containerName)
                    }
                    onManageBinariesRequested: function(containerName) {
                        card.manageBinariesRequested(containerName)
                    }
                    onOpenTerminalRequested: function(containerName) {
                        card.openTerminalRequested(containerName)
                    }
                    onOpenFileManagerRequested: function(containerName) {
                        card.openFileManagerRequested(containerName)
                    }
                    onViewLogsRequested: function(containerName) {
                        card.viewLogsRequested(containerName)
                    }
                    onUpgradeContainerRequested: function(containerName) {
                        card.upgradeContainerRequested(containerName)
                    }
                    onCloneContainerRequested: function(containerName) {
                        card.cloneContainerRequested(containerName)
                    }
                    onRemoveContainerRequested: function(containerName) {
                        card.removeContainerRequested(containerName)
                    }
                    onStartContainerRequested: function(containerName) {
                        card.startContainerRequested(containerName)
                    }
                    onStopContainerRequested: function(containerName) {
                        card.stopContainerRequested(containerName)
                    }
                    onRebootContainerRequested: function(containerName) {
                        card.rebootContainerRequested(containerName)
                    }
                }
            }
        }
        
        // Loading overlay - covers entire card
        Rectangle {
            anchors.fill: parent
            visible: card.isPending
            color: Kirigami.Theme.backgroundColor
            opacity: 0.8
            
            Behavior on opacity {
                NumberAnimation { duration: Kirigami.Units.shortDuration }
            }
            
            Controls.BusyIndicator {
                anchors.centerIn: parent
                running: card.isPending
                implicitWidth: Kirigami.Units.iconSizes.large
                implicitHeight: Kirigami.Units.iconSizes.large
            }
            
            // Block mouse interactions when pending
            MouseArea {
                anchors.fill: parent
                enabled: card.isPending
                preventStealing: true
                hoverEnabled: true
            }
        }
    }
}
