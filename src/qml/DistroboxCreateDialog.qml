/*
 *   SPDX-License-Identifier: GPL-3.0-or-later
 *   SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
 *   SPDX-FileCopyrightText: 2025 Thomas Duckworth <tduck@filotimoproject.org>
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: createDialog
    title: selectingImage ? i18n("Select image") : i18n("Create new container")
    padding: Kirigami.Units.largeSpacing
    standardButtons: Kirigami.Dialog.NoButton

    width: Math.min(root.width - Kirigami.Units.largeSpacing * 4, Kirigami.Units.gridUnit * 30)

    Kirigami.Separator {
        objectName: "dialogHeaderSeparator"
        parent: createDialog.header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
    }

    property var availableBackends: ["distrobox"]
    property string backend: availableBackends.includes("distrobox") ? "distrobox" : "kapsule"
    property string kapsuleImage: "images:archlinux"
    property var schemaSections: []
    property bool schemaLoaded: false
    property string loadedSchema: ""
    property var optionValues: ({})
    property string validationError: ""
    property bool kapsuleAdvancedOpen: false
    readonly property var presetImages: [
        "images:almalinux/10", "images:almalinux/10/cloud", "images:almalinux/8", "images:almalinux/8/cloud", "images:almalinux/9", "images:almalinux/9/cloud",
        "images:alpine/3.21", "images:alpine/3.21/cloud", "images:alpine/3.21/tinycloud", "images:alpine/3.22", "images:alpine/3.22/cloud", "images:alpine/3.22/tinycloud",
        "images:alpine/3.23", "images:alpine/3.23/cloud", "images:alpine/3.23/tinycloud", "images:alpine/3.24", "images:alpine/3.24/cloud", "images:alpine/3.24/tinycloud",
        "images:alpine/edge", "images:alpine/edge/cloud", "images:alpine/edge/tinycloud", "images:alt/Sisyphus", "images:alt/p11", "images:amazonlinux/2023",
        "images:archlinux", "images:archlinux/cloud", "images:archlinux/current", "images:archlinux/current/cloud", "images:busybox/1.38.0",
        "images:cachyos", "images:cachyos/cloud", "images:cachyos/current", "images:cachyos/current/cloud", "images:centos/10-Stream", "images:centos/10-Stream/cloud", "images:centos/9-Stream", "images:centos/9-Stream/cloud",
        "images:debian/12", "images:debian/12/cloud", "images:debian/13", "images:debian/13/cloud", "images:debian/14", "images:debian/14/cloud",
        "images:debian/bookworm", "images:debian/bookworm/cloud", "images:debian/forky", "images:debian/forky/cloud", "images:debian/trixie", "images:debian/trixie/cloud",
        "images:devuan/daedalus", "images:devuan/daedalus/cloud", "images:devuan/excalibur", "images:fedora/43", "images:fedora/43/cloud", "images:fedora/44", "images:fedora/44/cloud", "images:fedora/45", "images:fedora/45/cloud",
        "images:gentoo/current/openrc", "images:gentoo/current/systemd", "images:gentoo/openrc", "images:gentoo/systemd", "images:kali", "images:kali/cloud", "images:kali/current", "images:kali/current/cloud",
        "images:mint/vanessa", "images:mint/vanessa/cloud", "images:mint/vera", "images:mint/vera/cloud", "images:mint/victoria", "images:mint/victoria/cloud", "images:mint/virginia", "images:mint/virginia/cloud",
        "images:mint/wilma", "images:mint/wilma/cloud", "images:mint/xia", "images:mint/xia/cloud", "images:mint/zara", "images:mint/zara/cloud", "images:mint/zena", "images:mint/zena/cloud",
        "images:nixos/26.05", "images:nixos/26.11", "images:nixos/unstable", "images:openeuler/24.03", "images:openeuler/24.03/cloud",
        "images:opensuse/16.0", "images:opensuse/16.0/cloud", "images:opensuse/16.1", "images:opensuse/16.1/cloud", "images:opensuse/tumbleweed", "images:opensuse/tumbleweed/cloud",
        "images:openwrt/25.12", "images:openwrt/snapshot", "images:oracle/10", "images:oracle/10/cloud", "images:oracle/8", "images:oracle/8/cloud", "images:oracle/9", "images:oracle/9/cloud",
        "images:plamo/8.x", "images:plamo/9.x", "images:rockylinux/10", "images:rockylinux/10/cloud", "images:rockylinux/8", "images:rockylinux/8/cloud", "images:rockylinux/9", "images:rockylinux/9/cloud",
        "images:slackware", "images:slackware/15.0", "images:slackware/current", "images:ubuntu/22.04", "images:ubuntu/22.04/cloud", "images:ubuntu/24.04", "images:ubuntu/24.04/cloud",
        "images:ubuntu/26.04", "images:ubuntu/26.04/cloud", "images:ubuntu/26.10", "images:ubuntu/26.10/cloud", "images:ubuntu/jammy", "images:ubuntu/jammy/cloud", "images:ubuntu/noble", "images:ubuntu/noble/cloud",
        "images:ubuntu/resolute", "images:ubuntu/resolute/cloud", "images:ubuntu/stonking", "images:ubuntu/stonking/cloud", "images:voidlinux", "images:voidlinux/current", "images:voidlinux/current/musl", "images:voidlinux/musl"
    ]
    readonly property bool kapsuleNameValid: /^[a-z][a-z0-9-]*$/.test(nameField.text)
    property bool isCreating: false
    property var errorDialog
    required property var mainPage
    property bool selectingImage: false
    property bool advancedOpen: false

    // Indicates whether any advanced option is currently set,
    // so the user doesn't forget hidden changes.
    readonly property bool advancedModified: initCheckbox.checked || nvidiaCheckbox.checked || argsField.text.trim().length > 0 || createDialog.customHomePath.length > 0 || volumesModel.count > 0
    readonly property var modifiedKapsuleOptions: {
        const modified = [];
        for (const section of schemaSections) {
            for (const option of (section.options || [])) {
                if (JSON.stringify(optionValues[option.key]) !== JSON.stringify(option.default))
                    modified.push(option.title);
            }
        }
        return modified;
    }

    readonly property string advancedOptionsSummary: {
        const parts = [];

        if (initCheckbox.checked)
            parts.push(i18nc("Short name of advanced option", "systemd"));
        if (nvidiaCheckbox.checked)
            parts.push(i18nc("Short name of advanced option", "NVIDIA GPU"));
        if (argsField.text.trim().length > 0) {
            parts.push(i18nc("Short name of advanced option", "arguments"));
        }

        if (createDialog.customHomePath.length > 0) {
            parts.push(i18nc("Short name of advanced option", "custom home"));
        }

        if (volumesModel.count > 0) {
            parts.push(i18np("%1 volume", "%1 volumes", volumesModel.count));
        }

        return parts.join(i18nc("Separator between enabled advanced options", ", "));
    }

    property var availableImages: []

    property var filteredImages: []
    property string selectedImageFull: ""
    property string selectedImageDisplay: ""
    property bool selectedImageIsCustom: false
    property string imageSearchQuery: ""
    property string pendingContainerName: ""
    property string pendingBackend: ""
    property string customHomePath: ""

    Connections {
        target: kapsuleManager
        function onDataChanged() {
            if (createDialog.backend === "kapsule" && kapsuleManager.schema !== createDialog.loadedSchema) {
                createDialog.schemaLoaded = false;
                createDialog.readSchema();
            } else if (createDialog.backend === "kapsule" && !createDialog.schemaLoaded) {
                createDialog.readSchema();
            }
        }
        function onOperationFinished(name, action, success, error) {
            if (action === "create" && name === createDialog.pendingContainerName && createDialog.pendingBackend === "kapsule") {
                if (success) {
                    nameField.text = "";
                    createDialog.kapsuleImage = "images:archlinux";
                    createDialog.applyDefaults();
                    createDialog.kapsuleAdvancedOpen = false;
                    createDialog.validationError = "";
                }
                createDialog.isCreating = false;
                createDialog.pendingContainerName = "";
                createDialog.pendingBackend = "";
            }
        }
    }

    FolderDialog {
        id: mountDirectoryDialog
        property string optionKey: ""
        title: i18n("Select a directory to mount")
        onAccepted: {
            var path = distroBoxManager.resolveHostPath(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")));
            var current = createDialog.optionValues[optionKey] || [];
            if (current.indexOf(path) === -1)
                createDialog.setOption(optionKey, current.concat([path]));
        }
    }

    ListModel {
        id: volumesModel
    }

    FileDialog {
        id: iniFileDialog
        title: i18n("Choose .ini file")
        fileMode: FileDialog.OpenFile
        nameFilters: [i18n("INI files (*.ini)")]
        onAccepted: {
            distroBoxManager.assembleContainer(selectedFile);
        }
    }

    FolderDialog {
        id: homeDirectoryDialog
        title: i18n("Select custom home directory")
        onAccepted: {
            createDialog.customHomePath = distroBoxManager.resolveHostPath(selectedFolder.toString().replace("file://", ""));
        }
    }

    FolderDialog {
        id: volumeDirectoryDialog
        title: i18n("Select volume directory")
        onAccepted: {
            var volumePath = distroBoxManager.resolveHostPath(selectedFolder.toString().replace("file://", ""));
            // Check for duplicates
            for (var i = 0; i < volumesModel.count; i++) {
                if (volumesModel.get(i).path === volumePath) {
                    return; // Already exists, don't add
                }
            }
            volumesModel.append({
                "path": volumePath
            });
        }
    }

    customFooterActions: [
        Kirigami.Action {
            icon.name: "go-previous"
            text: i18n("Back")
            visible: createDialog.selectingImage
            onTriggered: createDialog.selectingImage = false
        },
        Kirigami.Action {
            icon.name: createDialog.isCreating ? "view-refresh" : "dialog-ok"
            text: createDialog.isCreating ? i18n("Creating…") : i18n("Create")
            visible: !createDialog.selectingImage
            enabled: !createDialog.isCreating && createDialog.availableBackends.includes(createDialog.backend) && (createDialog.backend !== "kapsule" || createDialog.schemaLoaded)
            onTriggered: createDialog.backend === "kapsule" ? createDialog.createKapsule() : createDialog.startCreation()
        },
        Kirigami.Action {
            icon.name: "document-open"
            text: i18n("Assemble")
            visible: !createDialog.selectingImage && createDialog.backend === "distrobox"
            enabled: !createDialog.isCreating
            onTriggered: {
                if (creationMonitorTimer.running) {
                    creationMonitorTimer.stop();
                }
                iniFileDialog.open();
                createDialog.close();
            }
        },
        Kirigami.Action {
            icon.name: "dialog-cancel"
            text: i18n("Cancel")
            visible: !createDialog.selectingImage
            enabled: !createDialog.isCreating
            onTriggered: {
                if (creationMonitorTimer.running) {
                    creationMonitorTimer.stop();
                }
                createDialog.pendingContainerName = "";
                createDialog.isCreating = false;
                createDialog.selectingImage = false;
                createDialog.advancedOpen = false;
                createDialog.close();
            }
        }
    ]

    function loadSchema() {
        if (schemaLoaded && loadedSchema === kapsuleManager.schema)
            return;
        schemaLoaded = false;
        readSchema();
        if (!schemaLoaded)
            kapsuleManager.refresh();
    }

    function readSchema() {
        var raw = kapsuleManager.schema;
        if (!raw) {
            if (kapsuleManager.schemaError)
                validationError = i18n("Could not read the container options from the Kapsule daemon: %1", kapsuleManager.schemaError);
            return;
        }
        try {
            var parsed = JSON.parse(raw);
            schemaSections = parsed.sections || [];
            applyDefaults();
            loadedSchema = raw;
            schemaLoaded = true;
            validationError = "";
        } catch (error) {
            validationError = i18n("The Kapsule daemon returned options that could not be read.");
        }
    }

    function applyDefaults() {
        var defaults = ({});
        for (var s = 0; s < schemaSections.length; ++s) {
            var options = schemaSections[s].options || [];
            for (var o = 0; o < options.length; ++o) {
                defaults[options[o].key] = options[o].default;
            }
        }
        createDialog.optionValues = defaults;
    }

    function setOption(key, value) {
        var updated = Object.assign({}, createDialog.optionValues);
        updated[key] = value;
        createDialog.optionValues = updated;
    }

    function optionEnabled(option) {
        if (!option.requires) {
            return true;
        }
        for (var key in option.requires) {
            if (createDialog.optionValues[key] !== option.requires[key]) {
                return false;
            }
        }
        return true;
    }

    function removeMount(key, path) {
        var current = createDialog.optionValues[key] || [];
        var index = current.indexOf(path);
        if (index === -1) {
            return;
        }
        var updated = current.slice();
        updated.splice(index, 1);
        createDialog.setOption(key, updated);
    }

    function createKapsule() {
        var name = nameField.text;
        if (!kapsuleNameValid) {
            validationError = i18n("Use lowercase letters, digits and dashes, starting with a letter.");
            return;
        }
        if (kapsuleManager.containerExists(name)) {
            validationError = i18n("A Kapsule container with this name already exists.");
            return;
        }
        if (!kapsuleImage.trim()) {
            validationError = i18n("Choose an image for the container.");
            return;
        }
        validationError = "";
        pendingContainerName = name;
        pendingBackend = "kapsule";
        isCreating = true;
        mainPage.setContainerPending("kapsule:" + name, true);
        var options = Object.assign({}, optionValues);
        for (var s = 0; s < schemaSections.length; ++s) {
            var sectionOptions = schemaSections[s].options || [];
            for (var i = 0; i < sectionOptions.length; ++i) {
                var option = sectionOptions[i];
                if (!optionEnabled(option))
                    delete options[option.key];
            }
        }
        kapsuleManager.createContainer(name, kapsuleImage.trim(), options);
        close();
    }

    onBackendChanged: {
        validationError = "";
        if (backend === "kapsule")
            loadSchema();
    }

    onOpened: {
        if (backend === "kapsule")
            loadSchema();
    }

    function finalizeCreation() {
        if (creationMonitorTimer.running) {
            creationMonitorTimer.stop();
        }

        isCreating = false;
        pendingContainerName = "";
        selectingImage = false;

        nameField.text = "";
        argsField.text = "";
        imageSearchQuery = "";
        initCheckbox.checked = false;
        nvidiaCheckbox.checked = false;
        createDialog.advancedOpen = false;
        createDialog.customHomePath = "";

        volumesModel.clear();

        if (availableImages && availableImages.length > 0) {
            selectedImageFull = availableImages[0].full;
            selectedImageDisplay = availableImages[0].display;
            selectedImageIsCustom = false;
        } else {
            selectedImageFull = "";
            selectedImageDisplay = "";
            selectedImageIsCustom = false;
        }

        if (imageSearchField) {
            imageSearchField.text = "";
        }

        updateFilteredImages("");
        createDialog.close();
    }

    function loadAvailableImages() {
        const images = JSON.parse(distroBoxManager.listAvailableImages());
        availableImages = images;
        if (images.length > 0 && !selectedImageFull) {
            selectedImageFull = images[0].full;
            selectedImageDisplay = images[0].display;
        }
        updateFilteredImages(imageSearchField ? imageSearchField.text : "");
    }

    function updateFilteredImages(query) {
        imageSearchQuery = query || "";
        var trimmed = imageSearchQuery.trim();
        var lowered = trimmed.toLowerCase();
        var images = backend === "kapsule"
            ? presetImages.map(function (image) { return { display: image, full: image }; })
            : (availableImages || []);
        filteredImages = images.filter(function (image) {
            return image.display.toLowerCase().includes(lowered) || image.full.toLowerCase().includes(lowered);
        });
        if (trimmed.length > 0)
            filteredImages = [{ display: i18n("Use custom image: %1", trimmed), full: trimmed, isCustom: true }].concat(filteredImages);
        if (typeof imageListView !== "undefined" && imageListView) {
            const selected = backend === "kapsule" ? kapsuleImage : selectedImageFull;
            imageListView.currentIndex = filteredImages.findIndex(function (image) { return image.full === selected && !image.isCustom; });
        }
    }

    function selectImage(image) {
        if (backend === "kapsule") {
            kapsuleImage = image.full;
        } else {
            selectedImageFull = image.full;
            selectedImageDisplay = image.isCustom ? image.full : image.display;
            selectedImageIsCustom = image.isCustom || false;
        }
        selectingImage = false;
        imageSearchField.text = "";
    }

    function getFullArgs() {
        var fullArgs = argsField.text.trim();
        if (createDialog.customHomePath.length > 0) {
            fullArgs += (fullArgs.length > 0 ? " " : "") + "--home \"" + createDialog.customHomePath + "\"";
        }
        // Add all volumes from the model
        for (var i = 0; i < volumesModel.count; i++) {
            var volumePath = volumesModel.get(i).path;
            fullArgs += (fullArgs.length > 0 ? " " : "") + "--volume \"" + volumePath + "\"";
        }
        if (initCheckbox.checked) {
            fullArgs += (fullArgs.length > 0 ? " " : "") + "--init --additional-packages \"systemd\"";
        }
        if (nvidiaCheckbox.checked) {
            fullArgs += (fullArgs.length > 0 ? " " : "") + "--nvidia";
        }
        return fullArgs;
    }

    function startCreation() {
        if (isCreating) {
            return;
        }

        var imageName = selectedImageFull || selectedImageDisplay;
        var safeName = nameField.text.trim().replace(/\s+/g, "-"); // sanitize whitespace

        if (safeName && imageName) {
            console.log("Creating container:", safeName, imageName, getFullArgs());
            selectingImage = false;
            isCreating = true;

            nameField.text = safeName; // reflect sanitized name in UI
            createTimer.start();
        } else {
            errorDialog.text = i18n("Name and Image fields are required");
            errorDialog.open();
        }
    }

    Timer {
        id: createTimer
        interval: 0
        onTriggered: {
            var imageName = selectedImageFull || selectedImageDisplay;
            var safeName = nameField.text.trim().replace(/\s+/g, "-");

            var success = distroBoxManager.createContainer(safeName, imageName, getFullArgs());

            if (success) {
                createDialog.pendingContainerName = safeName;
                var result = distroBoxManager.listContainers();
                var containers = [];
                try {
                    containers = JSON.parse(result);
                } catch (e) {
                    containers = [];
                }
                if (mainPage) {
                    mainPage.refreshRequested();
                }
                createDialog.selectingImage = false;

                var containerFound = false;
                if (createDialog.pendingContainerName && containers) {
                    for (var i = 0; i < containers.length; ++i) {
                        if (containers[i].name === createDialog.pendingContainerName) {
                            containerFound = true;
                            break;
                        }
                    }
                }

                if (containerFound) {
                    createDialog.finalizeCreation();
                } else {
                    createDialog.isCreating = true;
                    if (creationMonitorTimer.running) {
                        creationMonitorTimer.stop();
                    }
                    creationMonitorTimer.start();
                }
            } else {
                createDialog.isCreating = false;
                createDialog.pendingContainerName = "";
                if (creationMonitorTimer.running) {
                    creationMonitorTimer.stop();
                }
                errorDialog.text = i18n("Failed to create container. Please check your input and try again.");
                errorDialog.open();
            }
        }
    }

    Timer {
        id: creationMonitorTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (!createDialog.pendingContainerName || createDialog.pendingContainerName.trim() === "") {
                stop();
                createDialog.isCreating = false;
                return;
            }

            var result = distroBoxManager.listContainers();
            var containers = [];
            try {
                containers = JSON.parse(result);
            } catch (e) {
                containers = [];
            }
            if (mainPage) {
                mainPage.refreshRequested();
            }

            var containerFound = false;
            for (var i = 0; i < containers.length; ++i) {
                if (containers[i].name === createDialog.pendingContainerName) {
                    containerFound = true;
                    break;
                }
            }

            if (containerFound) {
                stop();
                createDialog.finalizeCreation();
            }
        }
    }

    onRejected: {
        if (createDialog.isCreating && createDialog.pendingBackend === "kapsule") {
            createDialog.close();
            return;
        }
        if (creationMonitorTimer.running) {
            creationMonitorTimer.stop();
        }
        pendingContainerName = "";
        isCreating = false;
        createDialog.close();
        createDialog.selectingImage = false;
        createDialog.advancedOpen = false;
    }

    Component.onCompleted: loadAvailableImages()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        // Busy overlay that covers the entire dialog content
        Item {
            id: busyOverlay
            visible: createDialog.isCreating
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 8

            // Semi-transparent background
            Rectangle {
                anchors.fill: parent
                color: Kirigami.Theme.backgroundColor
                opacity: 0.85
            }

            // Centered busy content
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Kirigami.Units.largeSpacing

                Controls.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: createDialog.isCreating
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                }

                Controls.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: i18n("Creating container…")
                    font.bold: true
                }

                Controls.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: i18n("This may take a few minutes")
                    color: Kirigami.Theme.disabledTextColor
                }
            }
        }

        ColumnLayout {
            id: formPage
            visible: !createDialog.selectingImage && !createDialog.isCreating
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                type: Kirigami.MessageType.Error
                visible: createDialog.validationError.length > 0
                text: createDialog.validationError
            }

            Kirigami.FormLayout {
                objectName: "createForm"
                Layout.fillWidth: true
                enabled: !createDialog.isCreating

                RowLayout {
                    objectName: "backendSelector"
                    Kirigami.FormData.label: i18n("Backend")
                    visible: createDialog.availableBackends.includes("distrobox") && createDialog.availableBackends.includes("kapsule")
                    Controls.RadioButton {
                        text: i18n("Distrobox")
                        enabled: createDialog.availableBackends.includes("distrobox")
                        checked: createDialog.backend === "distrobox"
                        onClicked: createDialog.backend = "distrobox"
                    }
                    Controls.RadioButton {
                        text: i18n("Kapsule")
                        enabled: createDialog.availableBackends.includes("kapsule")
                        checked: createDialog.backend === "kapsule"
                        onClicked: createDialog.backend = "kapsule"
                    }
                }

                Controls.TextField {
                    id: nameField
                    objectName: "containerNameField"
                    Kirigami.FormData.label: i18n("Name")
                    placeholderText: i18n("Fedora")
                    Layout.fillWidth: true

                    // Real-time whitespace sanitization
                    onTextChanged: {
                        var sanitized = text.replace(/\s+/g, "-");
                        if (sanitized !== text) {
                            text = sanitized;
                            cursorPosition = text.length;
                        }
                    }
                }

                ColumnLayout {
                    Kirigami.FormData.label: i18n("Image")
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing / 2

                    Controls.Button {
                        id: imageSelectButton
                        objectName: "distroboxImageButton"
                        Layout.fillWidth: true
                        icon.name: "view-list-icons"
                        text: (createDialog.backend === "kapsule" ? createDialog.kapsuleImage : createDialog.selectedImageDisplay) || i18n("Select container image…")
                        enabled: !createDialog.isCreating
                        onClicked: {
                            createDialog.selectingImage = true;
                            if (imageSearchField) {
                                imageSearchField.text = createDialog.imageSearchQuery;
                                imageSearchField.forceActiveFocus();
                            }
                            updateFilteredImages(imageSearchField ? imageSearchField.text : createDialog.imageSearchQuery);
                        }
                    }

                    Controls.Label {
                        Layout.fillWidth: true
                        visible: createDialog.backend === "distrobox" && createDialog.selectedImageFull.length > 0 && (createDialog.selectedImageFull !== createDialog.selectedImageDisplay || createDialog.selectedImageIsCustom)
                        text: createDialog.selectedImageIsCustom ? i18n("Custom image: %1", createDialog.selectedImageFull) : createDialog.selectedImageFull
                        wrapMode: Text.Wrap
                        color: createDialog.selectedImageIsCustom ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.disabledTextColor
                        font.italic: createDialog.selectedImageIsCustom
                    }
                }

                Kirigami.Separator {
                    objectName: "formHeaderSeparator"
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                }

                Controls.Button {
                    objectName: "distroboxAdvancedButton"
                    Layout.fillWidth: true
                    visible: createDialog.backend === "distrobox"
                    icon.name: createDialog.advancedOpen ? "arrow-down" : "arrow-right"
                    text: createDialog.advancedOpen ? i18n("Hide advanced options") : i18n("Show advanced options")
                    enabled: !createDialog.isCreating
                    onClicked: createDialog.advancedOpen = !createDialog.advancedOpen

                    Controls.ToolTip.visible: hovered && createDialog.advancedModified
                    Controls.ToolTip.text: i18n("Some advanced options are set")
                    Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                }

                Controls.Label {
                    Kirigami.FormData.label: ""
                    Layout.fillWidth: true
                    visible: createDialog.backend === "distrobox" && (createDialog.advancedModified || createDialog.advancedOpen)
                    wrapMode: Text.Wrap
                    color: createDialog.advancedModified ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.disabledTextColor
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    text: createDialog.advancedModified ? i18n("Using advanced options: %1", createDialog.advancedOptionsSummary) : i18n("No advanced options set")
                }

                // Advanced section content
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: createDialog.backend === "distrobox" && createDialog.advancedOpen
                    spacing: Kirigami.Units.largeSpacing

                    Controls.Label {
                        text: i18n("Container Integration")
                        font.bold: true
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Controls.CheckBox {
                            id: initCheckbox
                            objectName: "distroboxSystemdOption"
                            Layout.fillWidth: true
                            text: i18n("Enable systemd init support")
                            enabled: !createDialog.isCreating
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: i18n("Use systemd as the container's init system")
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.7
                        }
                    }
                    Controls.Label {
                        text: i18n("GPU")
                        font.bold: true
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Controls.CheckBox {
                            id: nvidiaCheckbox
                            objectName: "distroboxNvidiaOption"
                            Layout.fillWidth: true
                            text: i18n("Enable NVIDIA GPU support")
                            enabled: !createDialog.isCreating
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: i18n("Enable NVIDIA GPU access inside the container")
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.7
                        }
                    }

                    Controls.Label {
                        text: i18n("Additional Configuration")
                        font.bold: true
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Controls.TextField {
                            id: argsField
                            placeholderText: i18n("Additional arguments (optional)")
                            Layout.fillWidth: true
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: i18n("Pass additional arguments to the container creation command")
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.7
                        }
                    }

                    ColumnLayout {
                        Kirigami.FormData.label: i18n("Custom Home")
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing / 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            Controls.Button {
                                Layout.fillWidth: true
                                icon.name: "folder-open"
                                text: createDialog.customHomePath.length > 0 ? createDialog.customHomePath : i18n("Use custom home directory")
                                enabled: !createDialog.isCreating
                                onClicked: homeDirectoryDialog.open()
                            }

                            Controls.Button {
                                visible: createDialog.customHomePath.length > 0
                                enabled: !createDialog.isCreating
                                icon.name: "edit-clear"
                                onClicked: createDialog.customHomePath = ""
                                Controls.ToolTip.visible: hovered
                                Controls.ToolTip.text: i18n("Clear custom home directory")
                                Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                        }

                        Controls.Label {
                            Layout.fillWidth: true
                            visible: createDialog.customHomePath.length === 0
                            text: i18n("By default, the container will use your home directory")
                            wrapMode: Text.Wrap
                            color: Kirigami.Theme.disabledTextColor
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                        }
                    }

                    ColumnLayout {
                        Kirigami.FormData.label: i18n("Additional Volumes")
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing / 2

                            Repeater {
                                model: volumesModel

                                delegate: Controls.ItemDelegate {
                                    required property string path
                                    required property int index

                                    Layout.fillWidth: true
                                    contentItem: RowLayout {
                                        spacing: Kirigami.Units.smallSpacing

                                        Kirigami.Icon {
                                            source: "folder"
                                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                        }

                                        Controls.Label {
                                            Layout.fillWidth: true
                                            text: path
                                            elide: Text.ElideMiddle
                                        }

                                        Controls.Button {
                                            icon.name: "edit-delete-remove"
                                            text: i18n("Remove volume")
                                            display: Controls.AbstractButton.IconOnly
                                            flat: true
                                            enabled: !createDialog.isCreating
                                            onClicked: volumesModel.remove(index)
                                            Controls.ToolTip.visible: hovered
                                            Controls.ToolTip.text: i18n("Remove volume")
                                            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                                        }
                                    }
                                }
                            }

                            Controls.Button {
                                Layout.fillWidth: true
                                icon.name: "list-add"
                                text: i18n("Add Volume")
                                enabled: !createDialog.isCreating
                                onClicked: volumeDirectoryDialog.open()
                            }

                            Controls.Label {
                                Layout.fillWidth: true
                                visible: volumesModel.count === 0
                                text: i18n("Mount additional directories inside the container")
                                wrapMode: Text.Wrap
                                color: Kirigami.Theme.disabledTextColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }
                        }
                    }
                }

            Controls.Button {
                visible: createDialog.backend === "kapsule" && !createDialog.schemaLoaded && createDialog.validationError.length > 0
                text: i18n("Retry")
                onClicked: {
                    createDialog.validationError = "";
                    kapsuleManager.refresh();
                }
            }

            Controls.Label {
                visible: createDialog.backend === "kapsule" && !createDialog.schemaLoaded && createDialog.validationError.length === 0
                Layout.fillWidth: true
                text: i18n("Loading Kapsule options…")
                wrapMode: Text.Wrap
            }

            Controls.Button {
                objectName: "kapsuleAdvancedButton"
                visible: createDialog.backend === "kapsule"
                enabled: createDialog.schemaLoaded
                Layout.fillWidth: true
                icon.name: createDialog.kapsuleAdvancedOpen ? "arrow-down" : "arrow-right"
                text: createDialog.kapsuleAdvancedOpen ? i18n("Hide advanced options") : i18n("Show advanced options")
                onClicked: createDialog.kapsuleAdvancedOpen = !createDialog.kapsuleAdvancedOpen
            }

            Controls.Label {
                objectName: "kapsuleAdvancedSummary"
                Layout.fillWidth: true
                visible: createDialog.backend === "kapsule" && (createDialog.modifiedKapsuleOptions.length > 0 || createDialog.kapsuleAdvancedOpen)
                wrapMode: Text.Wrap
                color: createDialog.modifiedKapsuleOptions.length > 0 ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.disabledTextColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                text: createDialog.modifiedKapsuleOptions.length > 0
                    ? i18n("Modified advanced options: %1", createDialog.modifiedKapsuleOptions.join(i18nc("Separator between modified advanced options", ", ")))
                    : i18n("No advanced options set")
            }

            ColumnLayout {
                visible: createDialog.backend === "kapsule" && createDialog.kapsuleAdvancedOpen
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
        Repeater {
            model: createDialog.schemaSections

            delegate: ColumnLayout {
                id: sectionLayout
                Layout.fillWidth: true
                required property var modelData

                Controls.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: sectionLayout.modelData.title
                    font.bold: true
                }

                Repeater {
                    model: sectionLayout.modelData.options

                    delegate: Controls.Control {
                        id: optionWrapper
                        required property var modelData
                        Layout.fillWidth: true
                        contentItem: ColumnLayout {
                            id: optionLayout
                            spacing: Kirigami.Units.smallSpacing

                            Controls.CheckBox {
                                id: toggle
                                Layout.fillWidth: true
                                text: optionWrapper.modelData.title
                                visible: optionWrapper.modelData.type === "boolean"
                                enabled: createDialog.optionEnabled(optionWrapper.modelData)
                                checked: createDialog.optionValues[optionWrapper.modelData.key] === true
                                onToggled: createDialog.setOption(optionWrapper.modelData.key, checked)
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing
                                visible: optionWrapper.modelData.type === "array" && optionWrapper.modelData.key !== "custom_mounts"

                                RowLayout {
                                    Layout.fillWidth: true

                                    Controls.Label {
                                        Layout.fillWidth: true
                                        text: optionWrapper.modelData.title
                                    }

                                    Controls.Button {
                                        text: i18n("Add…")
                                        enabled: createDialog.optionEnabled(optionWrapper.modelData)
                                        onClicked: {
                                            mountDirectoryDialog.optionKey = optionWrapper.modelData.key;
                                            mountDirectoryDialog.open();
                                        }
                                    }
                                }

                                Repeater {
                                    model: createDialog.optionValues[optionWrapper.modelData.key] || []

                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        required property string modelData

                                        Controls.Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideMiddle
                                            text: parent.modelData
                                        }

                                        Controls.Button {
                                            icon.name: "list-remove"
                                            text: i18n("Remove")
                                            onClicked: createDialog.removeMount(optionWrapper.modelData.key, parent.modelData)
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing / 2
                                visible: optionWrapper.modelData.type === "array" && optionWrapper.modelData.key === "custom_mounts"

                                Repeater {
                                    model: createDialog.optionValues[optionWrapper.modelData.key] || []

                                    delegate: Controls.ItemDelegate {
                                        id: kapsuleVolume
                                        required property string modelData
                                        Layout.fillWidth: true
                                        contentItem: RowLayout {
                                            spacing: Kirigami.Units.smallSpacing
                                            Kirigami.Icon {
                                                source: "folder"
                                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                            }
                                            Controls.Label {
                                                Layout.fillWidth: true
                                                text: kapsuleVolume.modelData
                                                elide: Text.ElideMiddle
                                            }
                                            Controls.Button {
                                                icon.name: "edit-delete-remove"
                                                text: i18n("Remove volume")
                                                display: Controls.AbstractButton.IconOnly
                                                flat: true
                                                enabled: !createDialog.isCreating && createDialog.optionEnabled(optionWrapper.modelData)
                                                onClicked: createDialog.removeMount(optionWrapper.modelData.key, kapsuleVolume.modelData)
                                                Controls.ToolTip.visible: hovered
                                                Controls.ToolTip.text: i18n("Remove volume")
                                                Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                                            }
                                        }
                                    }
                                }
                                Controls.Button {
                                    Layout.fillWidth: true
                                    icon.name: "list-add"
                                    text: i18n("Add Volume")
                                    enabled: !createDialog.isCreating && createDialog.optionEnabled(optionWrapper.modelData)
                                    onClicked: {
                                        mountDirectoryDialog.optionKey = optionWrapper.modelData.key;
                                        mountDirectoryDialog.open();
                                    }
                                }
                                Controls.Label {
                                    Layout.fillWidth: true
                                    visible: (createDialog.optionValues[optionWrapper.modelData.key] || []).length === 0
                                    text: i18n("Mount additional directories inside the container")
                                    wrapMode: Text.Wrap
                                    color: Kirigami.Theme.disabledTextColor
                                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                                }
                            }

                            Controls.TextField {
                                Layout.fillWidth: true
                                placeholderText: optionWrapper.modelData.title
                                visible: optionWrapper.modelData.type !== "boolean" && optionWrapper.modelData.type !== "array"
                                enabled: createDialog.optionEnabled(optionWrapper.modelData)
                                text: createDialog.optionValues[optionWrapper.modelData.key] || ""
                                onTextEdited: createDialog.setOption(optionWrapper.modelData.key, text)
                            }

                            Controls.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                visible: optionWrapper.modelData.key !== "custom_mounts"
                                text: optionWrapper.modelData.description
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                opacity: 0.7
                            }
                        }
                    }
                }
            }
        }
            }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: createDialog.backend === "distrobox"
                type: Kirigami.MessageType.Information
                text: i18n("Use Assemble to pick a distrobox.ini manifest. Kontainer will run \"distrobox assemble create --file <manifest>\" to build every container listed there.")
            }

            Kirigami.Separator {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.bottomMargin: Kirigami.Units.smallSpacing
            }

            ColumnLayout {
                visible: createDialog.backend === "distrobox"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Controls.Label {
                    text: i18n("Command preview")
                    font.bold: true
                }

                Controls.Label {
                    Layout.fillWidth: true
                    text: "distrobox create --name " + ((nameField.text && nameField.text.trim().length > 0) ? nameField.text.trim().replace(/\s+/g, "-") : "…") + " --image " + (selectedImageFull || selectedImageDisplay || "…") + (getFullArgs().length > 0 ? " " + getFullArgs() : "") + " --yes"
                    wrapMode: Text.Wrap
                    font.family: "monospace"
                    font.italic: true
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    opacity: 0.7
                }
            }
        }

        ColumnLayout {
            id: imageSelectionLayout
            visible: createDialog.selectingImage && !createDialog.isCreating
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Kirigami.InlineMessage {
                objectName: "imageCatalogDescription"
                Layout.fillWidth: true
                visible: true
                type: Kirigami.MessageType.Information
                text: createDialog.backend === "kapsule"
                    ? i18n("Browse the <a href=\"https://images.linuxcontainers.org/\">full image catalog</a>, or enter a custom image.")
                    : i18n("This list shows images reported as compatible by Distrobox. You can also enter a custom image.")
                onLinkActivated: function(link) {
                    if (link === "https://images.linuxcontainers.org/")
                        Qt.openUrlExternally(link);
                }
            }

            Kirigami.InlineMessage {
                objectName: "imageCatalogError"
                Layout.fillWidth: true
                visible: createDialog.backend === "distrobox" && createDialog.availableImages.length === 0
                type: Kirigami.MessageType.Warning
                text: i18n("No compatible images were returned by Distrobox. Retry or enter a custom image below.")
            }

            Controls.Button {
                objectName: "imageCatalogRetry"
                visible: createDialog.backend === "distrobox" && createDialog.availableImages.length === 0
                text: i18n("Retry")
                icon.name: "view-refresh"
                onClicked: createDialog.loadAvailableImages()
            }

            Kirigami.SearchField {
                id: imageSearchField
                objectName: "imageSearchField"
                Layout.fillWidth: true
                enabled: !createDialog.isCreating
                placeholderText: i18n("Search or type a custom image…")
                onTextChanged: updateFilteredImages(text)
            }

            ListView {
                id: imageListView
                objectName: "imageSelectionList"
                Layout.fillWidth: true
                Layout.minimumHeight: Kirigami.Units.gridUnit * 8
                Layout.preferredHeight: Math.min(contentHeight, Kirigami.Units.gridUnit * 14)
                clip: true
                spacing: Kirigami.Units.smallSpacing
                enabled: !createDialog.isCreating
                interactive: createDialog.filteredImages.length > 0
                model: createDialog.filteredImages

                delegate: Controls.ItemDelegate {
                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    checkable: true
                    checked: !modelData.isCustom && (createDialog.backend === "kapsule" ? createDialog.kapsuleImage : createDialog.selectedImageFull) === modelData.full
                    onClicked: {
                        createDialog.selectImage(modelData);
                    }

                    contentItem: RowLayout {
                        spacing: Kirigami.Units.smallSpacing

                        // Distro color strip (like ContainerBadge with fallbackToDistroColors)
                        Rectangle {
                            Layout.preferredWidth: Kirigami.Units.smallSpacing
                            Layout.fillHeight: true
                            Layout.minimumHeight: Kirigami.Units.gridUnit * 2
                            radius: 4
                            color: modelData.isCustom ? Kirigami.Theme.neutralTextColor : distroBoxManager.getDistroColor(modelData.full)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing / 2

                            Controls.Label {
                                Layout.fillWidth: true
                                text: modelData.display
                                wrapMode: Text.Wrap
                                font.bold: true
                                color: modelData.isCustom ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
                            }

                            Controls.Label {
                                Layout.fillWidth: true
                                text: modelData.full
                                wrapMode: Text.Wrap
                                color: Kirigami.Theme.disabledTextColor
                                visible: modelData.full !== modelData.display && !modelData.isCustom
                            }
                        }
                    }
                }
            }

            Kirigami.PlaceholderMessage {
                Layout.fillWidth: true
                visible: createDialog.filteredImages.length === 0 && imageSearchField.text.trim().length === 0
                    && (createDialog.backend !== "distrobox" || createDialog.availableImages.length > 0)
                text: i18n("Type to search for images")
            }

        }
    }
}
