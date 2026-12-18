/*
 *   SPDX-License-Identifier: GPL-3.0-or-later
 *   SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
 *   SPDX-FileCopyrightText: 2025 Thomas Duckworth <tduck@filotimoproject.org>
 *   SPDX-FileCopyrightText: 2025 Hadi Chokr <hadichokr@icloud.com>
 */

import QtQuick
import QtCore

import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root

    width: 700
    height: 500

    title: i18n("Kontainer")

    About {
        id: aboutPage
        visible: false
    }

    property bool refreshing: false
    property bool containerEngineAvailable: true
    property var containerStats: ({})
    property var containerStorage: ({})
    property var backendCapabilities: ({})
    property var backendIds: []
    property var cachedDistroboxContainers: []

    // persistent settings storage using QtCore.Settings
    Settings {
        id: kontainerSettings
        category: "Appearance"
        property bool showColors: false
        property bool showStatus: false
    }

    property alias fallbackToDistroColors: kontainerSettings.showColors
    property alias showContainerStatus: kontainerSettings.showStatus

    readonly property var distroboxContainers: containersPage.containersList.filter(entry => entry.backend === "distrobox")
    readonly property var storageContainerIds: root.showContainerStatus && root.supportsAction("distrobox", "stats")
        ? root.cachedDistroboxContainers.map(entry => entry.engineId).filter(id => id).sort() : []
    readonly property string storageInventory: root.storageContainerIds.join(",")

    onStorageInventoryChanged: {
        if (storageContainerIds.length === 0)
            containerStorage = ({});
        distroBoxManager.requestContainerStorage(storageContainerIds);
    }

    function refresh() {
        kapsuleManager.refresh();
        updateContainers();
    }

    function updateContainers() {
        refreshing = true;

        root.backendIds = containerHub.availableBackends();
        root.backendCapabilities = containerHub.backendCapabilities();
        root.containerEngineAvailable = root.backendIds.length > 0;

        cachedDistroboxContainers = containerHub.containersForBackend("distrobox");
        containersPage.containersList = cachedDistroboxContainers.concat(containerHub.containersForBackend("kapsule"));
        refreshing = false;
    }

    function supportsAction(backendId, action) {
        var actions = root.backendCapabilities[backendId];
        return actions !== undefined && actions.indexOf(action) !== -1;
    }

    function setPending(containerKey, isPending) {
        containersPage.setContainerPending(containerKey, isPending);
    }

    function executeContainerOperation(containerKey, operation) {
        setPending(containerKey, true);

        // Execute operation asynchronously using Timer
        var timer = Qt.createQmlObject('import QtQuick; Timer {}', root);
        timer.interval = 100;
        timer.repeat = false;
        timer.triggered.connect(function() {
            operation();
            refresh();
            setPending(containerKey, false);
            timer.destroy();
        });
        timer.start();
    }

    Connections {
        target: distroBoxManager
        function onContainerCloneFinished(clonedName, success) {
            if (success) {
                refresh();
            }
        }
    }
    Connections {
        target: distroBoxManager
        function onContainerAssembleFinished(success) {
            if (success) {
                refresh()
            }
        }
    }

    Connections {
        target: distroBoxManager
        function onContainerStatsReady(stats) {
            var map = ({});
            for (var i = 0; i < stats.length; i++) {
                map["distrobox:" + stats[i].name] = stats[i];
            }
            containerStats = map;
        }
        function onContainerStorageReady(storage) {
            // A missing key is still loading; a checked ID without a result has no metric.
            const results = ({});
            for (const id of root.storageContainerIds)
                results[id] = storage[id] ?? null;
            root.containerStorage = results;
        }
    }

    Connections {
        target: kapsuleManager
        function onDataChanged() {
            var capabilities = Object.assign({}, root.backendCapabilities);
            delete capabilities.kapsule;
            Object.assign(capabilities, containerHub.capabilitiesForBackend("kapsule"));
            root.backendCapabilities = capabilities;
            root.backendIds = Object.keys(capabilities);
            root.containerEngineAvailable = root.backendIds.length > 0;
            containersPage.containersList = root.cachedDistroboxContainers.concat(containerHub.containersForBackend("kapsule"));
        }
        function onOperationIndeterminate(containerName, action, reason) {
            errorDialog.text = i18n("The Kapsule operation's result is unknown and it may still be running. Verify its status before trying again. If it has finished, restart Kontainer to unlock the action. %1", reason);
            errorDialog.open();
        }
        function onOperationFinished(containerName, action, success, error) {
            if (action.startsWith("image-"))
                return;
            setPending("kapsule:" + containerName, false);
            if (!success) {
                errorDialog.text = error.length > 0 ? error : i18n("The Kapsule operation failed.");
                errorDialog.open();
            }
            kapsuleManager.refresh();
        }
    }

    Timer {
        id: statsTimer
        interval: 5000
        repeat: true
        running: root.supportsAction("distrobox", "stats")
        onTriggered: distroBoxManager.requestContainerStats()
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.storageContainerIds.length > 0
        onTriggered: distroBoxManager.requestContainerStorage(root.storageContainerIds)
    }

    globalDrawer: MainGlobalDrawer {
        hasContainers: root.distroboxContainers.length > 0
        canCreateDistrobox: root.supportsAction("distrobox", "create")
        canCreateKapsule: root.supportsAction("kapsule", "create")
        fallbackToDistroColors: root.fallbackToDistroColors
        showContainerStatus: root.showContainerStatus
        onCreateRequested: function(backendId) {
            if (!createDialog.isCreating)
                createDialog.backend = backendId;
            createDialog.open();
        }
        onShortcutRequested: shortcutDialog.open()
        onCloneRequested: cloneDialog.openWithContainer(containerName)
        onShowContainerIconsToggled: root.fallbackToDistroColors = fallbackToDistroColors
        onShowContainerStatusToggled: root.showContainerStatus = status
        onAboutRequested: {
            if (root.pageStack.layers.currentItem !== aboutPage) {
                root.pageStack.layers.push(aboutPage);
            }
        }
    }

    ErrorDialog {
        id: errorDialog
    }
    DistroboxRemoveDialog {
        id: removeDialog
        mainPage: containersPage
        onRemoveRequested: function(backendId, containerName) {
            if (backendId === "kapsule") {
                root.setPending("kapsule:" + containerName, true);
                kapsuleManager.requestDeleteContainer(containerName, removeDialog.inventoryRevision);
            } else if (backendId === "distrobox") {
                if (distroBoxManager.removeContainer(containerName)) {
                    root.refresh();
                } else {
                    errorDialog.text = i18n("Failed to remove container");
                    errorDialog.open();
                }
            }
        }
    }
    DistroboxCreateDialog {
        id: createDialog
        errorDialog: errorDialog
        mainPage: containersPage
        availableBackends: root.backendIds
    }
    DistroboxShortcutDialog {
        id: shortcutDialog
        containersList: root.distroboxContainers
    }
    DistroboxCloneDialog {
        id: cloneDialog
        containersList: root.distroboxContainers
    }
    FilePickerDialog {
        id: packageFileDialog
    }

    pageStack.initialPage: MainContainersPage {
        id: containersPage
        fallbackToDistroColors: root.fallbackToDistroColors
        showContainerStatus: root.showContainerStatus
        appRefreshing: root.refreshing
        containerEngineAvailable: root.containerEngineAvailable
        containerStats: root.containerStats
        containerStorage: root.containerStorage
        backendCapabilities: root.backendCapabilities
        onCreateRequested: function(backendId) {
            if (!createDialog.isCreating)
                createDialog.backend = backendId;
            createDialog.open();
        }
        onUpgradeAllRequested: distroBoxManager.upgradeAllContainer()
        onRefreshRequested: refresh()
        onInitialLoadRequested: refresh()
        onInstallPackageRequested: function(containerName, containerImage) {
            packageFileDialog.containerName = containerName;
            packageFileDialog.containerImage = containerImage;
            packageFileDialog.open();
        }
        onManageApplicationsRequested: function(containerName) {
            var component = Qt.createComponent("ApplicationsWindow.qml");
            if (component.status === Component.Ready) {
                var window = component.createObject(root, {
                    containerName: containerName
                });
                window.show();
            } else {
                console.error("Error loading ApplicationsWindow:", component.errorString());
            }
        }
        onManageBinariesRequested: function(containerName) {
            var component = Qt.createComponent("BinariesWindow.qml");
            if (component.status === Component.Ready) {
                var window = component.createObject(root, {
                    containerName: containerName
                });
                window.show();
            } else {
                console.error("Error loading BinariesWindow:", component.errorString());
            }
        }
        onOpenTerminalRequested: function(backendId, containerName) {
            if (backendId === "kapsule") {
                kapsuleManager.enterContainer(containerName);
            } else {
                distroBoxManager.enterContainer(containerName);
            }
            // Refresh after 1 second to update container status (in case it was stopped and auto-started)
            var timer = Qt.createQmlObject('import QtQuick; Timer {}', root);
            timer.interval = 1000;
            timer.repeat = false;
            timer.triggered.connect(function() {
                refresh();
                timer.destroy();
            });
            timer.start();
        }
        onUpgradeContainerRequested: function(containerName) {
            distroBoxManager.upgradeContainer(containerName);
        }
        onOpenFileManagerRequested: function(containerName) {
            if (!distroBoxManager.openFileManager(containerName)) {
                applicationWindow().showPassiveNotification(i18n("Could not open the container home folder"), "short");
            }
        }
        onViewLogsRequested: function(containerName) {
            var component = Qt.createComponent("LogsWindow.qml");
            if (component.status === Component.Ready) {
                var window = component.createObject(root, {
                    containerName: containerName
                });
                window.show();
            } else {
                console.error("Error loading LogsWindow:", component.errorString());
            }
        }
        onCloneContainerRequested: function(containerName) {
            cloneDialog.openWithContainer(containerName);
        }
        onRemoveContainerRequested: function(backendId, containerName) {
            if (backendId === "distrobox" || backendId === "kapsule") {
                removeDialog.backendId = backendId;
                removeDialog.containerName = containerName;
                const container = containersPage.containersList.find(item => item.backend === backendId && item.name === containerName);
                removeDialog.containerState = container ? container.state : "unknown";
                removeDialog.inventoryRevision = kapsuleManager.inventoryRevision;
                removeDialog.open();
            }
        }
        onStartContainerRequested: function(backendId, containerName, setPending) {
            if (backendId === "kapsule") {
                root.setPending("kapsule:" + containerName, true);
                kapsuleManager.startContainer(containerName);
                return;
            }
            var start = function() { distroBoxManager.startContainer(containerName); };
            if (setPending) {
                executeContainerOperation(backendId + ":" + containerName, start);
            } else {
                start();
                refresh();
            }
        }
        onStopContainerRequested: function(backendId, containerName, setPending) {
            if (backendId === "kapsule") {
                root.setPending("kapsule:" + containerName, true);
                kapsuleManager.stopContainer(containerName);
                return;
            }
            var stop = function() { distroBoxManager.stopContainer(containerName); };
            if (setPending) {
                executeContainerOperation(backendId + ":" + containerName, stop);
            } else {
                stop();
                refresh();
            }
        }
        onRebootContainerRequested: function(backendId, containerName, setPending) {
            if (backendId === "kapsule") {
                root.setPending("kapsule:" + containerName, true);
                kapsuleManager.restartContainer(containerName);
                return;
            }
            var reboot = function() {
                distroBoxManager.rebootContainer(containerName);
            };
            if (setPending) {
                executeContainerOperation("distrobox:" + containerName, reboot);
            } else {
                reboot();
                refresh();
            }
        }
    }
}
