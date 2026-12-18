/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls as Controls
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
    property var containerStorage: ({})
    property bool showContainerStatus: false
    property string statusFilter: "all" // all | running | stopped
    property string sortMode: "name" // name | status
    property string searchText: ""
    property bool searching: false
    property var filteredContainers: []

    function updateView() {
        function isRunning(entry) {
            var status = (entry.status || "").toLowerCase();
            return entry.state === "running" || (entry.backend === "distrobox" && status.includes("paus"));
        }
        var list = page.containersList.slice();
        if (page.statusFilter === "running") {
            list = list.filter(function (entry) {
                return isRunning(entry);
            });
        } else if (page.statusFilter === "stopped") {
            list = list.filter(function (entry) {
                return !isRunning(entry);
            });
        }
        if (page.searchText !== "") {
            list = list.filter(function (entry) {
                return (entry.name || "").toLowerCase().indexOf(page.searchText.toLowerCase()) >= 0;
            });
        }
        if (page.sortMode === "status") {
            list.sort(function (a, b) {
                if (isRunning(a) === isRunning(b)) {
                    return (a.name || "").localeCompare(b.name || "");
                }
                return isRunning(a) ? -1 : 1;
            });
        } else {
            list.sort(function (a, b) {
                return (a.name || "").localeCompare(b.name || "");
            });
        }
        page.filteredContainers = list;
    }

    onContainersListChanged: updateView()
    onStatusFilterChanged: updateView()
    onSortModeChanged: updateView()
    onSearchTextChanged: updateView()

    property var backendCapabilities: ({})
    // Until the first listing answers, assume full capabilities so cards never
    // incubate an ActionToolBar with every action hidden.
    readonly property var effectiveCapabilities: Object.keys(backendCapabilities).length > 0 ? backendCapabilities : ({
        "distrobox": ["start", "stop", "restart", "terminal", "remove", "create", "upgrade", "upgradeAll", "clone", "assemble", "manageApplications", "manageBinaries", "installPackage", "openFileManager", "viewLogs", "stats"],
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
    signal openFileManagerRequested(string containerName)
    signal viewLogsRequested(string containerName)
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

    footer: Controls.ToolBar {
        visible: page.searching

        Kirigami.SearchField {
            id: searchField

            anchors.fill: parent
            placeholderText: i18n("Search containers…")
            onTextChanged: page.searchText = text
            Keys.onEscapePressed: page.searching = false

            onVisibleChanged: {
                if (visible) {
                    forceActiveFocus();
                } else if (text !== "") {
                    text = "";
                }
            }
        }
    }

    supportsRefreshing: true
    onRefreshingChanged: if (refreshing)
        page.refreshRequested()

    actions: [
        Kirigami.Action {
            text: i18n("Create…")
            icon.name: "list-add"
            shortcut: "Ctrl+N"
            enabled: page.canCreateDistrobox || page.canCreateKapsule
            onTriggered: page.createRequested(page.canCreateDistrobox ? "distrobox" : "kapsule")
        },
        Kirigami.Action {
            text: i18n("Upgrade all…")
            icon.name: "system-software-update"
            shortcut: "Ctrl+U"
            enabled: page.containerEngineAvailable && page.supportsAction("distrobox", "upgradeAll")
            visible: page.supportsAction("distrobox", "upgradeAll")
            onTriggered: page.upgradeAllRequested()
        },
        Kirigami.Action {
            text: i18n("Refresh")
            icon.name: "view-refresh"
            shortcut: "F5"
            onTriggered: page.refreshRequested()
        },
        Kirigami.Action {
            text: i18n("Search containers…")
            icon.name: "edit-find"
            shortcut: "Ctrl+F"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            onTriggered: page.searching = !page.searching
        },
        Kirigami.Action {
            text: i18n("Filter")
            icon.name: "view-filter"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            Kirigami.Action {
                text: i18n("All statuses")
                checkable: true
                checked: page.statusFilter === "all"
                onTriggered: page.statusFilter = "all"
            }
            Kirigami.Action {
                text: i18n("Running")
                checkable: true
                checked: page.statusFilter === "running"
                onTriggered: page.statusFilter = "running"
            }
            Kirigami.Action {
                text: i18n("Stopped")
                checkable: true
                checked: page.statusFilter === "stopped"
                onTriggered: page.statusFilter = "stopped"
            }
        },
        Kirigami.Action {
            text: i18n("Sort")
            icon.name: "view-sort-ascending"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            Kirigami.Action {
                text: i18n("By name")
                checkable: true
                checked: page.sortMode === "name"
                onTriggered: page.sortMode = "name"
            }
            Kirigami.Action {
                text: i18n("By status")
                checkable: true
                checked: page.sortMode === "status"
                onTriggered: page.sortMode = "status"
            }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        Kirigami.CardsListView {
            id: containersListView
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.filteredContainers

            delegate: ContainerCard {
                container: modelData
                fallbackToDistroColors: page.fallbackToDistroColors
                showContainerStatus: page.showContainerStatus
                isPending: page.pendingContainers[modelData.key] || false
                stats: page.containerStats[modelData.key] || null
                storage: modelData.backend === "distrobox" ? (page.containerStorage[modelData.engineId] ?? null) : null
                storagePending: modelData.backend === "distrobox" && !!modelData.engineId
                    && page.containerStorage[modelData.engineId] === undefined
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
                onOpenFileManagerRequested: function (containerName) {
                    page.openFileManagerRequested(containerName);
                }
                onViewLogsRequested: function (containerName) {
                    page.viewLogsRequested(containerName);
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
                isEmpty: page.containersList.length === 0
                isRefreshing: page.appRefreshing
                containerEngineAvailable: page.containerEngineAvailable
                canCreateDirectly: page.canCreateDistrobox || page.canCreateKapsule
                onCreateRequested: page.createRequested(page.canCreateDistrobox ? "distrobox" : "kapsule")
            }
        }
    }

    Component.onCompleted: {
        updateView();
        page.initialLoadRequested();
    }
}
