/*
 *   SPDX-License-Identifier: GPL-3.0-or-later
 *   SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami

/*
 * Kapsule container creation.
 *
 * Options are not hardcoded: they come from the daemon's GetCreateSchema, so a
 * new daemon option shows up here without changes. Known field types render as
 * dedicated controls; anything unknown falls back to a text field.
 */
Kirigami.Dialog {
    id: kapsuleDialog

    title: i18n("Create new Kapsule container")
    padding: Kirigami.Units.largeSpacing
    standardButtons: Kirigami.Dialog.NoButton

    width: Math.min(root.width - Kirigami.Units.largeSpacing * 4, Kirigami.Units.gridUnit * 32)

    property var errorDialog
    required property var mainPage

    property string containerName: ""
    property string imageName: "images:archlinux"
    property bool isCreating: false
    property var schemaSections: []
    property var optionValues: ({})
    property string validationError: ""

    readonly property var presetImages: [
        "images:archlinux",
        "images:fedora/41",
        "images:ubuntu/24.04",
        "images:debian/12",
        "images:alpine/3.21"
    ]

    readonly property bool nameIsValid: /^[a-z][a-z0-9-]*$/.test(containerName)

    Connections {
        target: kapsuleManager

        function onOperationFinished(name, action, success, error) {
            if (action === "create" && name === kapsuleDialog.containerName)
                kapsuleDialog.isCreating = false;
        }
    }

    onOpened: {
        loadSchema();
        nameField.forceActiveFocus();
    }

    FolderDialog {
        id: mountDirectoryDialog
        title: i18n("Select a directory to mount")
        onAccepted: {
            var path = selectedFolder.toString().replace("file://", "");
            var current = kapsuleDialog.optionValues[mountDirectoryDialog.optionKey] || [];
            if (current.indexOf(path) === -1) {
                var updated = current.slice();
                updated.push(path);
                kapsuleDialog.setOption(mountDirectoryDialog.optionKey, updated);
            }
        }
        property string optionKey: ""
    }

    function loadSchema() {
        if (kapsuleDialog.schemaSections.length > 0) {
            return;
        }
        var raw = kapsuleManager.createSchema();
        if (!raw) {
            kapsuleDialog.validationError = i18n("Could not read the container options from the Kapsule daemon.");
            return;
        }
        try {
            var parsed = JSON.parse(raw);
            kapsuleDialog.schemaSections = parsed.sections || [];
            kapsuleDialog.applyDefaults();
        } catch (error) {
            kapsuleDialog.validationError = i18n("The Kapsule daemon returned options that could not be read.");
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
        kapsuleDialog.optionValues = defaults;
    }

    function setOption(key, value) {
        var updated = Object.assign({}, kapsuleDialog.optionValues);
        updated[key] = value;
        kapsuleDialog.optionValues = updated;
    }

    function optionEnabled(option) {
        if (!option.requires) {
            return true;
        }
        for (var key in option.requires) {
            if (kapsuleDialog.optionValues[key] !== option.requires[key]) {
                return false;
            }
        }
        return true;
    }

    function removeMount(path) {
        var current = kapsuleDialog.optionValues["custom_mounts"] || [];
        var index = current.indexOf(path);
        if (index === -1) {
            return;
        }
        var updated = current.slice();
        updated.splice(index, 1);
        kapsuleDialog.setOption("custom_mounts", updated);
    }

    function create() {
        if (!kapsuleDialog.nameIsValid) {
            kapsuleDialog.validationError = i18n("Use lowercase letters, digits and dashes, starting with a letter.");
            return;
        }
        if (kapsuleManager.containerExists(kapsuleDialog.containerName)) {
            kapsuleDialog.validationError = i18n("A Kapsule container with this name already exists.");
            return;
        }
        if (kapsuleDialog.imageName.length === 0) {
            kapsuleDialog.validationError = i18n("Choose an image for the container.");
            return;
        }

        kapsuleDialog.validationError = "";
        kapsuleDialog.isCreating = true;
        // Pending state is keyed by backend, so a Distrobox container with the
        // same name keeps its own spinner.
        mainPage.setContainerPending("kapsule:" + kapsuleDialog.containerName, true);
        kapsuleManager.createContainer(kapsuleDialog.containerName, kapsuleDialog.imageName, kapsuleDialog.optionValues);
        kapsuleDialog.close();
    }

    customFooterActions: [
        Kirigami.Action {
            icon.name: kapsuleDialog.isCreating ? "view-refresh" : "dialog-ok"
            text: kapsuleDialog.isCreating ? i18n("Creating…") : i18n("Create")
            enabled: !kapsuleDialog.isCreating && kapsuleDialog.nameIsValid
            onTriggered: kapsuleDialog.create()
        },
        Kirigami.Action {
            icon.name: "dialog-cancel"
            text: i18n("Cancel")
            onTriggered: kapsuleDialog.close()
        }
    ]

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: kapsuleDialog.validationError.length > 0
            text: kapsuleDialog.validationError
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            Controls.TextField {
                id: nameField
                Kirigami.FormData.label: i18n("Name:")
                placeholderText: i18n("e.g. dev, gaming")
                text: kapsuleDialog.containerName
                onTextChanged: kapsuleDialog.containerName = text
            }

            Controls.ComboBox {
                id: imageField
                Kirigami.FormData.label: i18n("Image:")
                model: kapsuleDialog.presetImages
                editable: true
                currentIndex: 0
                onAccepted: kapsuleDialog.imageName = editText
                onCurrentTextChanged: kapsuleDialog.imageName = currentText
                Component.onCompleted: kapsuleDialog.imageName = currentText
            }
        }

        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: i18n("Images come from images.linuxcontainers.org. Other options below are provided by the Kapsule daemon.")
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            opacity: 0.7
        }

        Repeater {
            model: kapsuleDialog.schemaSections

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
                                enabled: kapsuleDialog.optionEnabled(optionWrapper.modelData)
                                checked: kapsuleDialog.optionValues[optionWrapper.modelData.key] === true
                                onToggled: kapsuleDialog.setOption(optionWrapper.modelData.key, checked)
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing
                                visible: optionWrapper.modelData.type === "array"

                                RowLayout {
                                    Layout.fillWidth: true

                                    Controls.Label {
                                        Layout.fillWidth: true
                                        text: optionWrapper.modelData.title
                                    }

                                    Controls.Button {
                                        text: i18n("Add…")
                                        enabled: kapsuleDialog.optionEnabled(optionWrapper.modelData)
                                        onClicked: {
                                            mountDirectoryDialog.optionKey = optionWrapper.modelData.key;
                                            mountDirectoryDialog.open();
                                        }
                                    }
                                }

                                Repeater {
                                    model: kapsuleDialog.optionValues[optionWrapper.modelData.key] || []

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
                                            onClicked: kapsuleDialog.removeMount(parent.modelData)
                                        }
                                    }
                                }
                            }

                            Controls.TextField {
                                Layout.fillWidth: true
                                placeholderText: optionWrapper.modelData.title
                                visible: optionWrapper.modelData.type !== "boolean" && optionWrapper.modelData.type !== "array"
                                enabled: kapsuleDialog.optionEnabled(optionWrapper.modelData)
                                text: kapsuleDialog.optionValues[optionWrapper.modelData.key] || ""
                                onTextEdited: kapsuleDialog.setOption(optionWrapper.modelData.key, text)
                            }

                            Controls.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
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