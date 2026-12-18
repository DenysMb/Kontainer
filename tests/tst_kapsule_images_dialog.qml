import QtQuick
import QtTest
import "../src/qml" as App

TestCase {
    id: root
    name: "KapsuleImagesDialog"
    when: windowShown
    width: 800
    height: 600

    function i18n(text, value, second) {
        if (value !== undefined) text = text.replace("%1", value);
        if (second !== undefined) text = text.replace("%2", second);
        return text;
    }
    property QtObject distroBoxManager: QtObject {
        function resolveHostPath(path) { return path; }
    }
    property QtObject kapsuleManager: QtObject {
        property string imagesJson: "[]"
        property string imagesError: ""
        property bool imagesLoading: false
        property int serviceGeneration: 0
        property bool canListImages: true
        property bool canImportImage: true
        property bool canDeleteImage: true
        property bool canRefreshImage: true
        property var configValues: ({})
        property string configError: ""
        property bool configLoading: false
        property int configRequests: 0
        property int listRequests: 0
        property var request: ({})
        signal dataChanged()
        signal operationFinished(string name, string action, bool success, string error)
        signal operationIndeterminate(string name, string action, string reason)
        function refreshImageList() { ++listRequests; }
        function refreshConfig() { ++configRequests; }
        function importImage(path, alias) { request = {kind: "image-import", path: path, target: alias}; }
        function deleteImage(fingerprint) { request = {kind: "image-delete", target: fingerprint}; }
        function refreshImage(alias) { request = {kind: "image-refresh", target: alias}; }
        function refreshAllImages() { request = {kind: "image-refresh-all", target: "all"}; }
    }
    Component { id: dialogComponent; App.KapsuleImagesDialog {} }

    function init() {
        kapsuleManager.imagesJson = '[{"fingerprint":"abcdef","aliases":[{"name":"example"}],"size":42}]';
        kapsuleManager.imagesError = "";
        kapsuleManager.imagesLoading = false;
        kapsuleManager.serviceGeneration = 0;
        kapsuleManager.canListImages = true;
        kapsuleManager.canImportImage = true;
        kapsuleManager.canDeleteImage = true;
        kapsuleManager.canRefreshImage = true;
        kapsuleManager.listRequests = 0;
        kapsuleManager.request = {};
        kapsuleManager.configValues = {};
        kapsuleManager.configError = "";
        kapsuleManager.configLoading = false;
        kapsuleManager.configRequests = 0;
    }
    function dialogFixture() {
        const dialog = createTemporaryObject(dialogComponent, root);
        verify(dialog !== null);
        dialog.open();
        tryVerify(() => dialog.opened);
        if (kapsuleManager.canListImages)
            tryCompare(kapsuleManager, "listRequests", 1);
        return dialog;
    }
    function confirmation(dialog) {
        const result = findChild(dialog, "confirmImageOperation");
        verify(result !== null);
        return result;
    }
    function test_listAndInvalidJson() {
        const dialog = dialogFixture();
        compare(kapsuleManager.listRequests, 1);
        compare(dialog.parsedImages.items.length, 1);
        compare(dialog.aliasNames(dialog.parsedImages.items[0]), "example");
        kapsuleManager.imagesJson = "{";
        compare(dialog.parsedImages.items.length, 0);
        verify(dialog.parsedImages.error.length > 0);
        kapsuleManager.imagesJson = "{}";
        verify(dialog.parsedImages.error.length > 0);
        kapsuleManager.imagesJson = "[]";
        compare(dialog.parsedImages.error, "");
        compare(dialog.parsedImages.items.length, 0);
    }
    function test_configurationAndImageFormatting() {
        kapsuleManager.configValues = {"default_container": "fixture", "default_image": "images:archlinux", "other_key": "value"};
        const dialog = dialogFixture();
        compare(kapsuleManager.configRequests, 1);
        compare(dialog.configKeys.length, 3);
        compare(dialog.configLabel("default_image"), "Default image");
        compare(dialog.configLabel("other_key"), "other_key");
        compare(dialog.formatSize(1048576), "1.0 MiB");
        compare(dialog.formatSize(42), "42 bytes");
        compare(dialog.formatSize(-1), "");
        kapsuleManager.serviceGeneration++;
        kapsuleManager.dataChanged();
        compare(kapsuleManager.configRequests, 2);
    }
    function test_actionButtonsShareRowsWhenSpaceAllows() {
        const dialog = dialogFixture();
        const select = findChild(dialog, "selectImageDirectoryButton");
        const importButton = findChild(dialog, "importImageButton");
        const refresh = findChild(dialog, "refreshImageButton");
        const refreshAll = findChild(dialog, "refreshAllImagesButton");
        tryVerify(() => select.width > 0 && refresh.width > 0);
        verify(select.y === importButton.y, "widths " + [dialog.width, findChild(dialog, "managementContent").width, select.parent.parent.width, select.parent.width].join(", "));
        tryCompare(refresh, "y", refreshAll.y);
        verify(importButton.x - select.x - select.width <= 12);
        verify(refreshAll.x - refresh.x - refresh.width <= 12);
    }

    function test_dialogScrollsOutsideImageList() {
        const values = {};
        for (let index = 0; index < 24; ++index)
            values["setting" + index] = "value";
        kapsuleManager.configValues = values;
        const dialog = dialogFixture();
        const content = findChild(dialog, "managementContent");
        const scroll = dialog.contentItem.contentItem;
        tryVerify(() => scroll.contentHeight > scroll.height);
        const before = scroll.contentY;
        mouseWheel(content, 10, 10, 0, -120);
        tryVerify(() => scroll.contentY > before);
    }

    function test_imageListScrollsIndependently() {
        const images = [];
        for (let index = 0; index < 30; ++index)
            images.push({fingerprint: "image-" + index, aliases: [], size: 42});
        kapsuleManager.imagesJson = JSON.stringify(images);
        const dialog = dialogFixture();
        const list = findChild(dialog, "imageList");
        tryVerify(() => list.contentHeight > list.height && list.height > 0);
        mouseWheel(list, 10, 10, 0, -120);
        tryVerify(() => list.contentY > 0);
    }
    function test_invalidFingerprintReportsError() {
        const dialog = dialogFixture();
        for (const invalid of ['[{"aliases":[]}]', '[{"fingerprint":""}]', '[{"fingerprint":123}]', '[null]']) {
            kapsuleManager.imagesJson = invalid;
            compare(dialog.parsedImages.items.length, 0);
            verify(dialog.parsedImages.error.length > 0, "Invalid image must not be silently omitted: " + invalid);
        }
        kapsuleManager.imagesJson = '[{"fingerprint":"valid","aliases":[]},{"aliases":[]}]';
        compare(dialog.parsedImages.items.length, 0);
        verify(dialog.parsedImages.error.length > 0, "A partially invalid list must report an error");
    }
    function test_indeterminateDoesNotEnableRetry() {
        const dialog = dialogFixture();
        dialog.requestConfirmation("image-import", "example", "/fixture/image");
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        confirm.accept();
        kapsuleManager.operationIndeterminate("example", "image-import", "Timeout");
        verify(dialog.operationPending);
        verify(dialog.operationError.includes("unknown"));
        compare(findChild(dialog, "importImageButton").enabled, false);
        kapsuleManager.operationFinished("example", "image-import", true, "");
        verify(!dialog.operationPending);
        compare(dialog.operationError, "");
    }
    function test_refreshAllRequiresExplicitConfirmation() {
        const dialog = dialogFixture();
        dialog.requestConfirmation("image-refresh-all", "all", "");
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        verify(findChild(confirm, "confirmationMessage").text.includes("other applications"));
        compare(kapsuleManager.request.kind, undefined);
        confirm.reject();
        compare(kapsuleManager.request.kind, undefined);
        dialog.requestConfirmation("image-refresh-all", "all", "");
        tryVerify(() => confirm.visible);
        confirm.accept();
        compare(kapsuleManager.request.kind, "image-refresh-all");
        kapsuleManager.operationFinished("all", "image-refresh-all", true, "");
        verify(!dialog.operationPending);
    }
    function test_serviceChangeReloadsImages() {
        const dialog = dialogFixture();
        dialog.selectedFingerprint = "abcdef";
        kapsuleManager.canListImages = false;
        kapsuleManager.serviceGeneration++;
        kapsuleManager.dataChanged();
        compare(dialog.selectedFingerprint, "");
        compare(kapsuleManager.listRequests, 1);
        kapsuleManager.canListImages = true;
        kapsuleManager.dataChanged();
        compare(kapsuleManager.listRequests, 2);
    }
    function test_serviceChangeInvalidatesConfirmation() {
        const dialog = dialogFixture();
        dialog.requestConfirmation("image-import", "example", "/fixture/image");
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        kapsuleManager.serviceGeneration++;
        confirm.accept();
        compare(kapsuleManager.request.kind, undefined);
        verify(dialog.operationError.includes("service changed"));
    }
    function test_importRequiresConfirmationAndWaitsForCompletion() {
        const dialog = dialogFixture();
        dialog.importPath = "/fixture/image directory";
        dialog.importAlias = "example";
        dialog.requestConfirmation("image-import", dialog.importAlias, dialog.importPath);
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        verify(findChild(confirm, "confirmationMessage").text.includes("alias may be replaced"));
        verify(findChild(confirm, "confirmationMessage").text.includes("/fixture/image directory"));
        compare(kapsuleManager.request.kind, undefined);
        confirm.accept();
        compare(kapsuleManager.request.kind, "image-import");
        compare(kapsuleManager.request.path, "/fixture/image directory");
        compare(kapsuleManager.request.target, "example");
        verify(dialog.operationPending);
        kapsuleManager.operationFinished("other", "image-import", true, "");
        verify(dialog.operationPending);
        kapsuleManager.operationFinished("example", "image-import", false, "Mock failure");
        verify(!dialog.operationPending);
        compare(dialog.operationError, "Mock failure");
        compare(dialog.importAlias, "example");
        compare(dialog.importPath, "/fixture/image directory");
    }
    function test_deleteWarningCancelAndSuccess() {
        const dialog = dialogFixture();
        dialog.selectedFingerprint = "abcdef";
        dialog.requestConfirmation("image-delete", "abcdef", "");
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        verify(findChild(confirm, "confirmationMessage").text.includes("other applications"));
        confirm.reject();
        compare(kapsuleManager.request.kind, undefined);
        dialog.requestConfirmation("image-delete", "abcdef", "");
        tryVerify(() => confirm.visible);
        confirm.accept();
        compare(kapsuleManager.request.kind, "image-delete");
        compare(kapsuleManager.request.target, "abcdef");
        verify(dialog.operationPending);
        kapsuleManager.operationFinished("abcdef", "image-delete", true, "");
        verify(!dialog.operationPending);
        verify(dialog.operationStatus.length > 0);
        compare(kapsuleManager.listRequests, 2);
    }
    function test_staleSelectionCannotDelete() {
        const dialog = dialogFixture();
        dialog.selectedFingerprint = "abcdef";
        dialog.requestConfirmation("image-delete", "abcdef", "");
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        kapsuleManager.imagesJson = "[]";
        confirm.accept();
        compare(kapsuleManager.request.kind, undefined);
        verify(!dialog.operationPending);
    }
    function test_refreshRequiresExplicitServerAlias() {
        const dialog = dialogFixture();
        dialog.requestConfirmation("image-refresh", "all", "");
        verify(!confirmation(dialog).visible);
        dialog.requestConfirmation("image-refresh", "images:fedora/41", "");
        const confirm = confirmation(dialog);
        tryVerify(() => confirm.visible);
        confirm.accept();
        compare(kapsuleManager.request.kind, "image-refresh");
        compare(kapsuleManager.request.target, "images:fedora/41");
        verify(dialog.operationPending);
        kapsuleManager.operationFinished("images:fedora/41", "image-refresh", false, "");
        compare(dialog.operationError, "The image operation failed.");
        verify(!dialog.operationPending);
    }
    function test_listBecomesAvailableAfterOpening() {
        kapsuleManager.canListImages = false;
        const dialog = dialogFixture();
        compare(kapsuleManager.listRequests, 0);
        kapsuleManager.canListImages = true;
        kapsuleManager.dataChanged();
        tryCompare(kapsuleManager, "listRequests", 1);
        kapsuleManager.dataChanged();
        compare(kapsuleManager.listRequests, 1);
    }
    function test_capabilitiesDisableActions() {
        kapsuleManager.canListImages = false;
        kapsuleManager.canImportImage = false;
        kapsuleManager.canDeleteImage = false;
        kapsuleManager.canRefreshImage = false;
        const dialog = dialogFixture();
        compare(kapsuleManager.listRequests, 0);
        dialog.selectedFingerprint = "abcdef";
        dialog.requestConfirmation("image-delete", "abcdef", "");
        verify(!confirmation(dialog).visible);
        dialog.requestConfirmation("image-import", "example", "/fixture/image");
        verify(!confirmation(dialog).visible);
        dialog.requestConfirmation("image-refresh", "images:example", "");
        verify(!confirmation(dialog).visible);
        compare(kapsuleManager.request.kind, undefined);
    }
}
