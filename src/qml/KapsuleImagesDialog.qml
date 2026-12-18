/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: imagesDialog
    title: i18n("Manage Kapsule")
    padding: Kirigami.Units.largeSpacing
    standardButtons: Kirigami.Dialog.Close
    preferredWidth: Kirigami.Units.gridUnit * 42

    property string importPath: ""
    property string importAlias: ""
    property string refreshAlias: ""
    property string pendingAction: ""
    property string pendingTarget: ""
    property string operationError: ""
    property string operationStatus: ""
    property string confirmationKind: ""
    property string confirmationTarget: ""
    property string confirmationPath: ""
    property double confirmationGeneration: 0
    property string selectedFingerprint: ""
    property bool initialListRequested: false
    property double observedGeneration: -1
    readonly property bool operationPending: pendingAction.length > 0
    readonly property var configKeys: Object.keys(kapsuleManager.configValues || {}).sort()
    readonly property bool validRefreshAlias: /^\S+:\S+$/.test(refreshAlias.trim())
    readonly property var parsedImages: parseImages(kapsuleManager.imagesJson)
    readonly property bool selectedImageAvailable: kapsuleManager.canListImages && !kapsuleManager.imagesLoading
        && !kapsuleManager.imagesError && !parsedImages.error
        && parsedImages.items.some(image => image.fingerprint === selectedFingerprint)

    function parseImages(raw) {
        if (!raw)
            return { items: [], error: "" };
        try {
            const parsed = JSON.parse(raw);
            if (!Array.isArray(parsed) || parsed.some(item => !item || typeof item !== "object" || typeof item.fingerprint !== "string" || item.fingerprint.length === 0))
                throw new Error("Invalid image list");
            return { items: parsed, error: "" };
        } catch (error) {
            return { items: [], error: i18n("The image list returned by Kapsule could not be read.") };
        }
    }

    function aliasNames(image) {
        if (!Array.isArray(image.aliases))
            return "";
        return image.aliases.filter(alias => alias && typeof alias.name === "string").map(alias => alias.name).join(", ");
    }

    function formatSize(size) {
        if (typeof size !== "number" || size < 0)
            return "";
        if (size < 1024)
            return i18n("%1 bytes", size);
        if (size < 1048576)
            return i18n("%1 KiB", (size / 1024).toFixed(1));
        if (size < 1073741824)
            return i18n("%1 MiB", (size / 1048576).toFixed(1));
        return i18n("%1 GiB", (size / 1073741824).toFixed(1));
    }

    function configLabel(key) {
        if (key === "default_container")
            return i18n("Default container");
        if (key === "default_image")
            return i18n("Default image");
        return key;
    }

    function requestConfirmation(kind, target, path) {
        if (operationPending || !target)
            return;
        if ((kind === "image-import" && (!kapsuleManager.canImportImage || !path))
                || (kind === "image-delete" && (!kapsuleManager.canDeleteImage || !selectedImageAvailable || target !== selectedFingerprint))
                || (kind === "image-refresh" && (!kapsuleManager.canRefreshImage || !/^\S+:\S+$/.test(target)))
                || (kind === "image-refresh-all" && (!kapsuleManager.canRefreshImage || target !== "all")))
            return;
        if (kind !== "image-import" && kind !== "image-delete" && kind !== "image-refresh" && kind !== "image-refresh-all")
            return;
        confirmationKind = kind;
        confirmationTarget = target;
        confirmationPath = path || "";
        confirmationGeneration = kapsuleManager.serviceGeneration;
        confirmOperation.open();
    }

    function confirmAndRun() {
        const kind = confirmationKind;
        const target = confirmationTarget;
        const path = confirmationPath;
        confirmationKind = "";
        confirmationTarget = "";
        confirmationPath = "";
        if (operationPending || !target)
            return;
        if (confirmationGeneration !== kapsuleManager.serviceGeneration) {
            operationError = i18n("The Kapsule service changed. Review the image and confirm again.");
            return;
        }
        if ((kind === "image-import" && (!kapsuleManager.canImportImage || !path))
                || (kind === "image-delete" && (!kapsuleManager.canDeleteImage || !selectedImageAvailable || target !== selectedFingerprint))
                || (kind === "image-refresh" && (!kapsuleManager.canRefreshImage || !/^\S+:\S+$/.test(target)))
                || (kind === "image-refresh-all" && (!kapsuleManager.canRefreshImage || target !== "all")))
            return;
        if (kind !== "image-import" && kind !== "image-delete" && kind !== "image-refresh" && kind !== "image-refresh-all")
            return;
        pendingAction = kind;
        pendingTarget = target;
        operationError = "";
        operationStatus = i18n("Operation in progress…");
        if (kind === "image-import")
            kapsuleManager.importImage(path, target);
        else if (kind === "image-delete")
            kapsuleManager.deleteImage(target);
        else if (kind === "image-refresh")
            kapsuleManager.refreshImage(target);
        else
            kapsuleManager.refreshAllImages();
    }

    function requestInitialList() {
        if (opened && kapsuleManager.canListImages && !initialListRequested) {
            initialListRequested = true;
            if (!kapsuleManager.imagesLoading)
                kapsuleManager.refreshImageList();
        }
    }

    onOpened: {
        observedGeneration = kapsuleManager.serviceGeneration;
        kapsuleManager.refreshConfig();
        requestInitialList();
    }
    onClosed: initialListRequested = false

    Connections {
        target: kapsuleManager
        function onDataChanged() {
            if (imagesDialog.observedGeneration !== kapsuleManager.serviceGeneration) {
                imagesDialog.observedGeneration = kapsuleManager.serviceGeneration;
                imagesDialog.initialListRequested = false;
                imagesDialog.selectedFingerprint = "";
                if (imagesDialog.opened)
                    kapsuleManager.refreshConfig();
            }
            imagesDialog.requestInitialList();
        }
        function onOperationIndeterminate(name, action, reason) {
            if (action !== imagesDialog.pendingAction || name !== imagesDialog.pendingTarget || !imagesDialog.operationPending)
                return;
            imagesDialog.operationStatus = "";
            imagesDialog.operationError = i18n("The result is unknown and the operation may still be running. Verify its status outside Kontainer. If it has finished, restart Kontainer to unlock image operations. %1", reason);
        }
        function onOperationFinished(name, action, success, error) {
            if (action !== imagesDialog.pendingAction || name !== imagesDialog.pendingTarget || !imagesDialog.operationPending)
                return;
            imagesDialog.pendingAction = "";
            imagesDialog.pendingTarget = "";
            if (success) {
                imagesDialog.operationError = "";
                imagesDialog.operationStatus = action === "image-refresh" || action === "image-refresh-all"
                    ? i18n("Refresh request completed. Some images may not have updated; verify the image list.")
                    : i18n("Image operation completed.");
                if (kapsuleManager.canListImages)
                    kapsuleManager.refreshImageList();
            } else {
                imagesDialog.operationStatus = "";
                imagesDialog.operationError = error || i18n("The image operation failed.");
            }
        }
    }

    FolderDialog {
        id: importFolderDialog
        title: i18n("Select an image directory")
        onAccepted: {
            try {
                imagesDialog.importPath = distroBoxManager.resolveHostPath(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")));
            } catch (error) {
                imagesDialog.operationError = i18n("The selected directory could not be read.");
            }
        }
    }

    Kirigami.Dialog {
        id: confirmOperation
        objectName: "confirmImageOperation"
        title: i18n("Confirm image operation")
        standardButtons: Kirigami.Dialog.Yes | Kirigami.Dialog.No
        onAccepted: imagesDialog.confirmAndRun()
        onRejected: {
            imagesDialog.confirmationKind = "";
            imagesDialog.confirmationTarget = "";
            imagesDialog.confirmationPath = "";
        }
        Controls.Label {
            objectName: "confirmationMessage"
            width: Kirigami.Units.gridUnit * 26
            wrapMode: Text.Wrap
            text: imagesDialog.confirmationKind === "image-import"
                ? i18n("Import '%1' as '%2'? An existing alias may be replaced.", imagesDialog.confirmationPath, imagesDialog.confirmationTarget)
                : imagesDialog.confirmationKind === "image-delete"
                ? i18n("Delete image %1? This shared Incus image and all its aliases may be used by other applications. Deleting its fingerprint affects every alias and cannot be undone.", imagesDialog.confirmationTarget)
                : imagesDialog.confirmationKind === "image-refresh-all"
                ? i18n("Refresh all auto-update images in the shared Incus cache? This may change images used by other applications.")
                : i18n("Refresh images matching '%1' in the shared Incus cache? This may affect multiple images used by other applications.", imagesDialog.confirmationTarget)
        }
    }

    ColumnLayout {
        id: contentLayout
        objectName: "managementContent"
        implicitWidth: Kirigami.Units.gridUnit * 40
        width: parent.width
        spacing: Kirigami.Units.largeSpacing
        Controls.Label { text: i18n("Configuration"); font.bold: true }
        Controls.Label {
            objectName: "configLoadingLabel"
            visible: kapsuleManager.configLoading
            text: i18n("Loading configuration…")
        }
        Kirigami.InlineMessage {
            objectName: "configErrorMessage"
            Layout.fillWidth: true
            visible: !kapsuleManager.configLoading && kapsuleManager.configError.length > 0
            type: Kirigami.MessageType.Error
            text: kapsuleManager.configError
        }
        Controls.Button {
            objectName: "configRetryButton"
            visible: !kapsuleManager.configLoading && kapsuleManager.configError.length > 0
            text: i18n("Retry")
            icon.name: "view-refresh"
            onClicked: kapsuleManager.refreshConfig()
        }
        Controls.Label {
            objectName: "configEmptyLabel"
            visible: !kapsuleManager.configLoading && !kapsuleManager.configError && imagesDialog.configKeys.length === 0
            text: i18n("No configuration found.")
        }
        GridLayout {
            Layout.fillWidth: true
            columns: width >= Kirigami.Units.gridUnit * 25 ? 2 : 1
            Repeater {
                model: !kapsuleManager.configLoading && !kapsuleManager.configError ? imagesDialog.configKeys : []
                delegate: ColumnLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    Controls.Label {
                        text: imagesDialog.configLabel(parent.modelData)
                        font.bold: true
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
        Kirigami.Separator { Layout.fillWidth: true }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: imagesDialog.operationError.length > 0
            text: imagesDialog.operationError
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: imagesDialog.operationStatus.length > 0
            text: imagesDialog.operationStatus
            wrapMode: Text.Wrap
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: !kapsuleManager.canListImages
            text: i18n("Image listing is not available from this Kapsule service.")
            wrapMode: Text.Wrap
        }
        GridLayout {
            Layout.fillWidth: true
            columns: width >= Kirigami.Units.gridUnit * 26 ? 3 : 1
            Controls.Label { text: i18n("Images"); font.bold: true; Layout.fillWidth: true }
        Controls.Button {
            objectName: "refreshImageListButton"
            icon.name: "view-refresh"
            text: i18n("Refresh image list")
            enabled: kapsuleManager.canListImages && !kapsuleManager.imagesLoading && !imagesDialog.operationPending
            onClicked: kapsuleManager.refreshImageList()
        }
        Controls.Button {
            objectName: "deleteImageButton"
            icon.name: "edit-delete"
            text: i18n("Delete selected image…")
            enabled: kapsuleManager.canDeleteImage && !imagesDialog.operationPending && imagesDialog.selectedImageAvailable
            onClicked: imagesDialog.requestConfirmation("image-delete", imagesDialog.selectedFingerprint, "")
        }
        }
        Controls.Label {
            visible: kapsuleManager.canListImages && kapsuleManager.imagesLoading
            text: i18n("Loading images…")
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: kapsuleManager.imagesError.length > 0 || imagesDialog.parsedImages.error.length > 0
            text: kapsuleManager.imagesError || imagesDialog.parsedImages.error
        }
        Controls.Label {
            visible: kapsuleManager.canListImages && !kapsuleManager.imagesLoading && !kapsuleManager.imagesError && !imagesDialog.parsedImages.error && imagesDialog.parsedImages.items.length === 0
            text: i18n("No images found.")
        }
        ListView {
            id: imageList
            objectName: "imageList"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, Kirigami.Units.gridUnit * 10)
            clip: true
            model: imagesDialog.parsedImages.items
            delegate: Controls.ItemDelegate {
                id: imageDelegate
                required property var modelData
                width: imageList.width
                highlighted: imagesDialog.selectedFingerprint === modelData.fingerprint
                onClicked: imagesDialog.selectedFingerprint = modelData.fingerprint
                contentItem: ColumnLayout {
                    Controls.Label {
                        Layout.fillWidth: true
                        text: imagesDialog.aliasNames(imageDelegate.modelData) || i18n("No aliases")
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: imageDelegate.modelData.fingerprint
                        elide: Text.ElideMiddle
                        Controls.ToolTip.visible: imageDelegate.hovered && truncated
                        Controls.ToolTip.text: text
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        visible: typeof imageDelegate.modelData.size === "number" && imageDelegate.modelData.size >= 0
                        text: imagesDialog.formatSize(imageDelegate.modelData.size)
                    }
                }
            }
        }
        Kirigami.Separator { Layout.fillWidth: true }
        GridLayout {
        Layout.fillWidth: true
        columns: 1
        columnSpacing: Kirigami.Units.largeSpacing
        ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        Controls.Label { text: i18n("Import image"); font.bold: true }
        Controls.TextField {
            objectName: "importAliasField"
            Layout.fillWidth: true
            placeholderText: i18n("Image alias")
            text: imagesDialog.importAlias
            enabled: kapsuleManager.canImportImage && !imagesDialog.operationPending
            onTextEdited: imagesDialog.importAlias = text
        }
        GridLayout {
        Layout.alignment: Qt.AlignLeft
        columns: parent.width >= selectDirectoryButton.implicitWidth + importButton.implicitWidth + columnSpacing ? 2 : 1
        Controls.Button {
            id: selectDirectoryButton
            objectName: "selectImageDirectoryButton"
            icon.name: "folder-open"
            text: i18n("Select image directory…")
            enabled: kapsuleManager.canImportImage && !imagesDialog.operationPending
            onClicked: importFolderDialog.open()
        }
        Controls.Button {
            id: importButton
            objectName: "importImageButton"
            text: i18n("Import image…")
            enabled: kapsuleManager.canImportImage && !imagesDialog.operationPending && imagesDialog.importPath.length > 0 && imagesDialog.importAlias.trim().length > 0
            onClicked: imagesDialog.requestConfirmation("image-import", imagesDialog.importAlias.trim(), imagesDialog.importPath)
        }
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: imagesDialog.importPath.length > 0
            text: imagesDialog.importPath
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
        }
        }
        ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        Controls.Label { text: i18n("Refresh cached image"); font.bold: true }
        Controls.TextField {
            objectName: "refreshAliasField"
            Layout.fillWidth: true
            placeholderText: i18n("Server and alias (server:alias)")
            text: imagesDialog.refreshAlias
            enabled: kapsuleManager.canRefreshImage && !imagesDialog.operationPending
            onTextEdited: imagesDialog.refreshAlias = text
        }
        GridLayout {
        Layout.alignment: Qt.AlignLeft
        columns: parent.width >= refreshImageButton.implicitWidth + refreshAllButton.implicitWidth + columnSpacing ? 2 : 1
        Controls.Button {
            id: refreshImageButton
            objectName: "refreshImageButton"
            text: i18n("Refresh cached image…")
            enabled: kapsuleManager.canRefreshImage && !imagesDialog.operationPending && imagesDialog.validRefreshAlias
            onClicked: imagesDialog.requestConfirmation("image-refresh", imagesDialog.refreshAlias.trim(), "")
        }
        Controls.Button {
            id: refreshAllButton
            objectName: "refreshAllImagesButton"
            text: i18n("Refresh all…")
            enabled: kapsuleManager.canRefreshImage && !imagesDialog.operationPending
            onClicked: imagesDialog.requestConfirmation("image-refresh-all", "all", "")
        }
        }
        }
        }
    }
}
