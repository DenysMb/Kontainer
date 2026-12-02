/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page

    property var containersList: []
    property bool appRefreshing: false
    property bool fallbackToDistroColors: false
    property bool containerEngineAvailable: true
    property var pendingContainers: ({}) // Map of containerName -> bool
    property var containerStats: ({})
    property bool showContainerStatus: false

    property var backendCapabilities: ({})
    // Until the first listing answers, assume full capabilities so cards never
    // incubate an ActionToolBar with every action hidden.
    readonly property var effectiveCapabilities: Object.keys(backendCapabilities).length > 0 ? backendCapabilities : ({
        "distrobox": ["start", "stop", "restart", "terminal", "remove", "create", "upgrade", "upgradeAll", "clone", "assemble", "manageApplications", "manageBinaries", "installPackage", "stats"],
        "kapsule": ["start", "stop", "terminal", "create"]
    })

    readonly property bool canCreateDistrobox: (backendCapabilities.distrobox ?? []).includes("create")
    readonly property bool canCreateKapsule: (backendCapabilities.kapsule ?? []).includes("create")

    signal createRequested(string backendId)
    signal upgradeAllRequested
    signal refreshRequested
    signal initialLoadRequested
    signal installPackageRequested(string containerName, string containerImage)
    signal manageApplicationsRequested(string containerName)
    signal manageBinariesRequested(string containerName)
    signal openTerminalRequested(string backendId, string containerName)
    signal upgradeContainerRequested(string containerName)
    signal cloneContainerRequested(string containerName)
    signal removeContainerRequested(string backendId, string containerName)
    signal startContainerRequested(string backendId, string containerName, bool setPending)
    signal stopContainerRequested(string backendId, string containerName, bool setPending)
    signal rebootContainerRequested(string backendId, string containerName, bool setPending)

    function setContainerPending(containerKey, isPending) {
        var pending = Object.assign({}, page.pendingContainers);
        if (isPending) {
            pending[containerKey] = true;
        } else {
            delete pending[containerKey];
        }
        page.pendingContainers = pending;
        page.pendingContainersChanged();
    }

    function supportsAction(backendId, action) {
        var actions = page.effectiveCapabilities[backendId];
        return actions !== undefined && actions.indexOf(action) !== -1;
    }

    spacing: Kirigami.Units.smallSpacing
    padding: Kirigami.Units.smallSpacing

    title: i18n("Containers")

    supportsRefreshing: true
    onRefreshingChanged: if (refreshing)
        page.refreshRequested()

    actions: [
        Kirigami.Action {
            text: i18n("Create…")
            icon.name: "list-add"
            enabled: page.canCreateDistrobox || page.canCreateKapsule
            onTriggered: page.createRequested(page.canCreateDistrobox ? "distrobox" : "kapsule")
        },
        Kirigami.Action {
            text: i18n("Upgrade all…")
            icon.name: "system-software-update"
            enabled: page.containerEngineAvailable && page.supportsAction("distrobox", "upgradeAll")
            visible: page.supportsAction("distrobox", "upgradeAll")
            onTriggered: page.upgradeAllRequested()
        },
        Kirigami.Action {
            text: i18n("Refresh")
            icon.name: "view-refresh"
            onTriggered: page.refreshRequested()
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        Kirigami.CardsListView {
            id: containersListView
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.containersList

            delegate: ContainerCard {
                container: modelData
                fallbackToDistroColors: page.fallbackToDistroColors
                showContainerStatus: page.showContainerStatus
                isPending: page.pendingContainers[modelData.key] || false
                stats: page.containerStats[modelData.key] || null
                supportedActions: page.effectiveCapabilities[modelData.backend] || []
                onInstallPackageRequested: function (containerName, containerImage) {
                    page.installPackageRequested(containerName, containerImage);
                }
                onManageApplicationsRequested: function (containerName) {
                    page.manageApplicationsRequested(containerName);
                }
                onManageBinariesRequested: function (containerName) {
                    page.manageBinariesRequested(containerName);
                }
                onOpenTerminalRequested: function (containerName) {
                    page.openTerminalRequested(modelData.backend, containerName);
                }
                onUpgradeContainerRequested: function (containerName) {
                    page.upgradeContainerRequested(containerName);
                }
                onCloneContainerRequested: function (containerName) {
                    page.cloneContainerRequested(containerName);
                }
                onRemoveContainerRequested: function (containerName) {
                    page.removeContainerRequested(modelData.backend, containerName);
                }
                onStartContainerRequested: function (containerName) {
                    page.startContainerRequested(modelData.backend, containerName, true);
                }
                onStopContainerRequested: function (containerName) {
                    page.stopContainerRequested(modelData.backend, containerName, true);
                }
                onRebootContainerRequested: function (containerName) {
                    page.rebootContainerRequested(modelData.backend, containerName, true);
                }
            }

            ContainerListStatus {
                isEmpty: containersListView.count === 0
                isRefreshing: page.appRefreshing
                containerEngineAvailable: page.containerEngineAvailable
                canCreateDirectly: page.canCreateDistrobox || page.canCreateKapsule
                onCreateRequested: page.createRequested(page.canCreateDistrobox ? "distrobox" : "kapsule")
            }
        }
    }

    Component.onCompleted: page.initialLoadRequested()
}
