import QtQuick
import QtTest
import "../src/qml" as App

TestCase {
    id: root
    name: "CreateDialogGeometry"
    when: windowShown
    width: 700
    height: 500

    function i18n(text, value) { return value === undefined ? text : text.replace("%1", value); }
    function setContainerPending(key, pending) {}
    function i18nc(context, text) { return text; }
    function i18np(singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count); }

    property QtObject distroBoxManager: QtObject {
        property string imagesJson: "[]"
        function listAvailableImages() { return imagesJson; }
        function getDistroColor(image) { return "#777777"; }
    }
    property QtObject kapsuleManager: QtObject {
        property string schema: '{"sections":[{"title":"Mounts","options":[{"key":"session_mode","title":"Session Mode","description":"Own bus","type":"boolean","default":false},{"key":"dbus_mux","title":"D-Bus Multiplexer","description":"Requires session mode","type":"boolean","default":false,"requires":{"session_mode":true}},{"key":"custom_mounts","title":"Volumes","description":"Mount directories","type":"array","default":[]}]}]}'
        property string schemaError: ""
        property var lastRequest: ({})
        function refresh() {}
        function containerExists(name) { return false; }
        function createContainer(name, image, options) { lastRequest = {name: name, image: image, options: options}; }
        signal dataChanged()
        signal operationFinished(string name, string action, bool success, string error)
    }

    Component {
        id: dialogComponent
        App.DistroboxCreateDialog {
            mainPage: root
        }
    }

    function visibleTexts(item) {
        let values = [];
        if (item.visible && typeof item.text === "string" && item.text.length > 0)
            values.push(item.text);
        for (const child of item.children || [])
            values = values.concat(visibleTexts(child));
        return values;
    }

    function createKapsuleFixture() {
        const dialog = createTemporaryObject(dialogComponent, root);
        verify(dialog !== null);
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.backend = "kapsule";
        dialog.open();
        tryVerify(() => dialog.visible && dialog.schemaLoaded);
        const name = findChild(dialog, "containerNameField");
        verify(name !== null);
        name.text = "fixture-container";
        dialog.kapsuleImage = "images:fedora/41";
        dialog.setOption("session_mode", true);
        dialog.setOption("custom_mounts", ["/fixture/volume"]);
        return dialog;
    }

    function test_imageCatalogFailureAndRetry() {
        distroBoxManager.imagesJson = "[]";
        const dialog = createTemporaryObject(dialogComponent, root);
        dialog.open();
        tryVerify(() => dialog.visible);
        findChild(dialog, "distroboxImageButton").clicked();
        const error = findChild(dialog, "imageCatalogError");
        const retry = findChild(dialog, "imageCatalogRetry");
        verify(error !== null && error.visible);
        verify(retry !== null && retry.visible);
        retry.clicked();
        verify(error.visible);
        verify(retry.visible);
        dialog.updateFilteredImages("quay.io/fedora/fedora:44");
        compare(dialog.filteredImages[0].full, "quay.io/fedora/fedora:44");
        verify(dialog.filteredImages[0].isCustom);
        dialog.selectImage(dialog.filteredImages[0]);
        compare(dialog.selectedImageFull, "quay.io/fedora/fedora:44");
        findChild(dialog, "distroboxImageButton").clicked();
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.backend = "kapsule";
        verify(!error.visible);
        verify(!retry.visible);
        dialog.backend = "distrobox";
        distroBoxManager.imagesJson = '[{"display":"Fedora","full":"quay.io/fedora/fedora:44"}]';
        retry.clicked();
        compare(dialog.availableImages.length, 1);
        verify(!error.visible);
        verify(!retry.visible);
        distroBoxManager.imagesJson = "[]";
    }

    function test_imageSelectorUsesBackendSuggestionsAndCustomInput() {
        const dialog = createTemporaryObject(dialogComponent, root);
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.availableImages = [{display: "Fedora", full: "quay.io/fedora/fedora:43"}];
        dialog.open();
        tryVerify(() => dialog.visible);
        dialog.backend = "distrobox";
        dialog.updateFilteredImages("fedora");
        compare(dialog.filteredImages.length, 2);
        verify(dialog.filteredImages[0].isCustom);
        dialog.selectImage(dialog.filteredImages[0]);
        compare(dialog.selectedImageFull, "fedora");
        compare(dialog.selectedImageDisplay, "fedora");
        dialog.backend = "kapsule";
        dialog.updateFilteredImages("fedora");
        verify(dialog.filteredImages.length > 2);
        compare(dialog.filteredImages[1].full, "images:fedora/43");
        dialog.selectImage(dialog.filteredImages[1]);
        compare(dialog.kapsuleImage, "images:fedora/43");
        compare(dialog.selectedImageFull, "fedora");
        dialog.updateFilteredImages("images:ubuntu/custom");
        dialog.selectImage(dialog.filteredImages[0]);
        compare(dialog.kapsuleImage, "images:ubuntu/custom");
        dialog.backend = "distrobox";
        compare(dialog.selectedImageFull, "fedora");
    }

    function test_kapsuleImageButtonOpensSelector() {
        const dialog = createKapsuleFixture();
        const button = findChild(dialog, "distroboxImageButton");
        compare(button.text, "images:fedora/41");
        button.clicked();
        verify(dialog.selectingImage);
        compare(dialog.filteredImages.length, dialog.presetImages.length);
        const description = findChild(dialog, "imageCatalogDescription");
        const search = findChild(dialog, "imageSearchField");
        const list = findChild(dialog, "imageSelectionList");
        verify(description.text.includes("https://images.linuxcontainers.org/"));
        verify(description.text.includes("custom image"));
        verify(description.visible);
        verify(description.y + description.height <= search.y);
        verify(search.y + search.height <= list.y);
        dialog.backend = "distrobox";
        verify(description.text.includes("compatible by Distrobox"));
        dialog.backend = "kapsule";
        verify(dialog.presetImages.includes("images:fedora/45"));
        verify(dialog.presetImages.includes("images:ubuntu/26.04"));
        verify(!dialog.presetImages.includes("images:fedora/41"));
        dialog.selectImage({full: "images:debian/12", display: "images:debian/12"});
        verify(!dialog.selectingImage);
        compare(button.text, "images:debian/12");
        dialog.createKapsule();
        compare(kapsuleManager.lastRequest.image, "images:debian/12");
        kapsuleManager.operationFinished("fixture-container", "create", false, "");
    }

    function test_kapsuleSuccessClearsForm() {
        const dialog = createKapsuleFixture();
        const name = findChild(dialog, "containerNameField");
        dialog.createKapsule();
        compare(kapsuleManager.lastRequest.name, "fixture-container");
        compare(kapsuleManager.lastRequest.image, "images:fedora/41");
        compare(kapsuleManager.lastRequest.options.session_mode, true);
        compare(kapsuleManager.lastRequest.options.custom_mounts[0], "/fixture/volume");
        kapsuleManager.operationFinished("fixture-container", "create", true, "");
        dialog.open();
        tryVerify(() => dialog.visible);
        compare(name.text, "", "Successful creation should clear the name");
        compare(dialog.kapsuleImage, "images:archlinux");
        compare(dialog.optionValues.session_mode, false, "Successful creation should restore boolean defaults");
        compare(dialog.optionValues.custom_mounts.length, 0, "Successful creation should clear selected volumes");
    }

    function test_kapsuleFailurePreservesForm() {
        const dialog = createKapsuleFixture();
        const name = findChild(dialog, "containerNameField");
        dialog.createKapsule();
        kapsuleManager.operationFinished("fixture-container", "create", false, "Simulated error");
        dialog.open();
        tryVerify(() => dialog.visible);
        compare(name.text, "fixture-container");
        compare(dialog.kapsuleImage, "images:fedora/41");
        compare(dialog.optionValues.session_mode, true);
        compare(dialog.optionValues.custom_mounts[0], "/fixture/volume");
    }

    function test_kapsuleCollapsedOptionsIndicated() {
        const dialog = createTemporaryObject(dialogComponent, root);
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.backend = "kapsule";
        dialog.open();
        tryVerify(() => dialog.visible && dialog.schemaLoaded);
        compare(dialog.kapsuleAdvancedOpen, false);
        const summary = findChild(dialog, "kapsuleAdvancedSummary");
        verify(summary !== null);
        verify(!summary.visible);
        dialog.setOption("session_mode", true);
        dialog.setOption("custom_mounts", ["/fixture/volume"]);
        tryVerify(() => summary.visible);
        compare(dialog.optionValues.session_mode, true);
        compare(dialog.optionValues.custom_mounts[0], "/fixture/volume");
        verify(summary.text.startsWith("Modified advanced options:"));
        verify(summary.text.includes("Session Mode"));
        verify(summary.text.includes("Volumes"));
        dialog.setOption("session_mode", false);
        dialog.setOption("custom_mounts", []);
        tryVerify(() => !summary.visible);
    }

    function test_disabledDependencyIsIndicatedButNotSent() {
        const dialog = createKapsuleFixture();
        dialog.setOption("dbus_mux", true);
        dialog.setOption("session_mode", false);
        const summary = findChild(dialog, "kapsuleAdvancedSummary");
        verify(summary !== null);
        tryVerify(() => summary.visible);
        compare(dialog.optionValues.dbus_mux, true);
        verify(summary.text.startsWith("Modified advanced options:"));
        verify(summary.text.includes("D-Bus Multiplexer"));
        dialog.createKapsule();
        compare(kapsuleManager.lastRequest.options.session_mode, false);
        verify(!Object.prototype.hasOwnProperty.call(kapsuleManager.lastRequest.options, "dbus_mux"));
        compare(dialog.optionValues.dbus_mux, true);
        kapsuleManager.operationFinished("fixture-container", "create", false, "Simulated error");
    }

    function test_distroboxCollapsedOptionsIndicated() {
        const dialog = createTemporaryObject(dialogComponent, root);
        dialog.open();
        tryVerify(() => dialog.visible);
        const form = findChild(dialog, "createForm");
        const repeater = findVolumeRepeater(form);
        verify(repeater !== null);
        compare(dialog.advancedOpen, false);
        const systemd = findChild(dialog, "distroboxSystemdOption");
        const nvidia = findChild(dialog, "distroboxNvidiaOption");
        verify(systemd && nvidia);
        systemd.checked = true;
        nvidia.checked = true;
        repeater.model.append({path: "/fixture/volume"});
        tryVerify(() => dialog.advancedModified);
        verify(dialog.advancedOptionsSummary.includes("systemd"));
        verify(dialog.advancedOptionsSummary.includes("NVIDIA GPU"));
        tryVerify(() => visibleTexts(form).some(text => text.startsWith("Using advanced options:")));
    }

    function findVolumeRepeater(item) {
        if (item.model && typeof item.model.append === "function" && typeof item.itemAt === "function")
            return item;
        const children = item.children || [];
        for (const child of children) {
            const result = findVolumeRepeater(child);
            if (result)
                return result;
        }
        return null;
    }

    function test_volumesStayAligned() {
        const dialog = createTemporaryObject(dialogComponent, root);
        verify(dialog !== null);
        dialog.advancedOpen = true;
        dialog.open();
        tryVerify(() => dialog.visible);
        const form = findChild(dialog, "createForm");
        verify(form !== null);
        const repeater = findVolumeRepeater(form);
        verify(repeater !== null, "Could not locate the volume repeater");
        repeater.model.append({ path: "/home/user/first" });
        repeater.model.append({ path: "/home/user/a-very-long-volume-directory-name" });
        tryCompare(repeater, "count", 2);
        const first = repeater.itemAt(0);
        const second = repeater.itemAt(1);
        tryVerify(() => first.width > 0 && second.width > 0);
        wait(400);
        fuzzyCompare(first.mapToItem(null, 0, 0).x, second.mapToItem(null, 0, 0).x, 1);
        fuzzyCompare(first.width, second.width, 1);
        verify(first.mapToItem(null, 0, first.height).y <= second.mapToItem(null, 0, 0).y);
    }

    function findMountRepeater(item) {
        if (item.visible && typeof item.itemAt === "function" && item.count === 2 && item.itemAt(0) && item.itemAt(0).modelData === "/first")
            return item;
        const children = item.children || [];
        for (const child of children) {
            const result = findMountRepeater(child);
            if (result)
                return result;
        }
        return null;
    }

    function test_kapsuleMountsAlign() {
        const dialog = createTemporaryObject(dialogComponent, root);
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.backend = "kapsule";
        dialog.kapsuleAdvancedOpen = true;
        dialog.open();
        dialog.setOption("custom_mounts", ["/first", "/a-long-mount-path"]);
        wait(400);
        const repeater = findMountRepeater(findChild(dialog, "createForm"));
        verify(repeater !== null, "Could not locate the custom mounts repeater");
        const first = repeater.itemAt(0);
        const second = repeater.itemAt(1);
        verify(first.width > 0 && second.width > 0);
        fuzzyCompare(first.mapToItem(null, 0, 0).x, second.mapToItem(null, 0, 0).x, 1);
        fuzzyCompare(first.width, second.width, 1);
        verify(first.mapToItem(null, 0, first.height).y <= second.mapToItem(null, 0, 0).y);
    }

    function test_dialogHeaderSeparator_data() {
        return [
            {tag: "distrobox-short", backend: "distrobox", expanded: false},
            {tag: "distrobox-long", backend: "distrobox", expanded: true},
            {tag: "kapsule-short", backend: "kapsule", expanded: false},
            {tag: "kapsule-long", backend: "kapsule", expanded: true}
        ];
    }

    function test_dialogHeaderSeparator(data) {
        const dialog = createTemporaryObject(dialogComponent, root);
        verify(dialog !== null);
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.backend = data.backend;
        dialog.advancedOpen = data.backend === "distrobox" && data.expanded;
        dialog.kapsuleAdvancedOpen = data.backend === "kapsule" && data.expanded;
        dialog.open();
        tryVerify(() => dialog.visible && dialog.header && dialog.header.visible);
        if (data.expanded) {
            const paths = Array.from({length: 8}, (_, index) => "/fixture/volume-" + index);
            if (data.backend === "kapsule") {
                dialog.setOption("custom_mounts", paths);
            } else {
                const repeater = findVolumeRepeater(findChild(dialog, "createForm"));
                verify(repeater !== null);
                for (const path of paths)
                    repeater.model.append({path: path});
            }
        }
        const separator = findChild(dialog, "dialogHeaderSeparator");
        verify(separator !== null, "Expected the dialog header separator");
        tryVerify(() => separator.visible && separator.width > 0 && dialog.header.width > 0);
        wait(400);
        if (data.expanded)
            verify(findChild(dialog, "createForm").height > dialog.height - dialog.header.height,
                   "Expanded fixture must exceed the available dialog height");
        fuzzyCompare(separator.width, dialog.header.width, 1);
        fuzzyCompare(separator.mapToItem(null, 0, 0).x, dialog.header.mapToItem(null, 0, 0).x, 1);
        fuzzyCompare(separator.mapToItem(null, 0, separator.height).y,
                     dialog.header.mapToItem(null, 0, dialog.header.height).y, 1);
    }

    function test_formHeaderSeparator_data() {
        return [
            {tag: "distrobox-normal", backend: "distrobox", windowWidth: 700},
            {tag: "kapsule-normal", backend: "kapsule", windowWidth: 700},
            {tag: "distrobox-narrow", backend: "distrobox", windowWidth: 420},
            {tag: "kapsule-narrow", backend: "kapsule", windowWidth: 420}
        ];
    }

    function test_formHeaderSeparator(data) {
        const originalWidth = root.width;
        root.width = data.windowWidth;
        try {
            const dialog = createTemporaryObject(dialogComponent, root);
            verify(dialog !== null);
            dialog.availableBackends = ["distrobox", "kapsule"];
            dialog.backend = data.backend;
            dialog.open();
            tryVerify(() => dialog.visible);
            const separator = findChild(dialog, "formHeaderSeparator");
            const name = findChild(dialog, "containerNameField");
            const image = findChild(dialog, "distroboxImageButton");
            const advanced = findChild(dialog, data.backend === "distrobox" ? "distroboxAdvancedButton" : "kapsuleAdvancedButton");
            verify(separator && name && image && advanced, "Expected the form controls and common separator");
            tryVerify(() => separator.visible && image.visible && advanced.visible && separator.width > 0);
            wait(400);
            const imageBottom = image.mapToItem(null, 0, image.height).y;
            const separatorTop = separator.mapToItem(null, 0, 0).y;
            const separatorBottom = separator.mapToItem(null, 0, separator.height).y;
            const advancedTop = advanced.mapToItem(null, 0, 0).y;
            verify(imageBottom <= separatorTop, "Separator should appear below Image");
            verify(separatorBottom <= advancedTop, "Separator should appear above advanced options");
            fuzzyCompare(separator.mapToItem(null, 0, 0).x, name.mapToItem(null, 0, 0).x, 1);
            fuzzyCompare(separator.width, name.width, 1);
        } finally {
            root.width = originalWidth;
        }
    }

    function test_mainFieldsAlign() {
        const dialog = createTemporaryObject(dialogComponent, root);
        verify(dialog !== null);
        dialog.availableBackends = ["distrobox", "kapsule"];
        dialog.open();
        tryVerify(() => dialog.visible);
        const name = findChild(dialog, "containerNameField");
        const image = findChild(dialog, "distroboxImageButton");
        verify(name !== null);
        verify(image !== null);
        tryVerify(() => name.width > 0 && image.width > 0);
        wait(400);
        const namePosition = name.mapToItem(null, 0, 0);
        const imagePosition = image.mapToItem(null, 0, 0);
        fuzzyCompare(namePosition.x, imagePosition.x, 1);
        fuzzyCompare(name.width, image.width, 1);
        const selector = findChild(dialog, "backendSelector");
        const distroAdvanced = findChild(dialog, "distroboxAdvancedButton");
        const kapsuleAdvanced = findChild(dialog, "kapsuleAdvancedButton");
        const kapsuleImage = findChild(dialog, "distroboxImageButton");
        verify(selector && distroAdvanced && kapsuleAdvanced && kapsuleImage);
        const form = findChild(dialog, "createForm");
        const nameX = name.mapToItem(form, 0, 0).x;
        const nameWidth = name.width;
        const selectorWidth = selector.width;
        const advancedWidth = distroAdvanced.width;
        fuzzyCompare(selector.mapToItem(form, 0, 0).x, nameX, 1);
        fuzzyCompare(distroAdvanced.mapToItem(form, 0, 0).x, nameX, 1);
        fuzzyCompare(advancedWidth, nameWidth, 1);
        dialog.backend = "kapsule";
        wait(400);
        verify(selector.visible && name.visible && kapsuleImage.visible && kapsuleAdvanced.visible);
        const kapsuleNameX = name.mapToItem(form, 0, 0).x;
        fuzzyCompare(kapsuleNameX, nameX, 1);
        fuzzyCompare(selector.mapToItem(form, 0, 0).x, kapsuleNameX, 1);
        fuzzyCompare(selector.width, selectorWidth, 1);
        fuzzyCompare(kapsuleImage.mapToItem(form, 0, 0).x, kapsuleNameX, 1);
        fuzzyCompare(kapsuleImage.width, name.width, 1);
        fuzzyCompare(kapsuleAdvanced.mapToItem(form, 0, 0).x, kapsuleNameX, 1);
        fuzzyCompare(kapsuleAdvanced.width, name.width, 1);
        fuzzyCompare(name.width, nameWidth, 1);
    }
}
