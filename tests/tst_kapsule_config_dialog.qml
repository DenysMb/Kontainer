/*
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtTest
import "../src/qml" as App

TestCase {
    id: root
    name: "KapsuleConfigDialog"
    when: windowShown
    width: 700
    height: 500

    function i18n(text) { return text; }

    property QtObject kapsuleManager: QtObject {
        property var configValues: ({})
        property string configError: ""
        property bool configLoading: false
        property int serviceGeneration: 0
        property int refreshCalls: 0
        signal dataChanged()
        function refreshConfig() {
            ++refreshCalls;
            configLoading = true;
            dataChanged();
        }
    }

    Component { id: dialogComponent; App.KapsuleConfigDialog {} }

    function init() {
        kapsuleManager.configValues = {};
        kapsuleManager.configError = "";
        kapsuleManager.configLoading = false;
        kapsuleManager.serviceGeneration = 0;
        kapsuleManager.refreshCalls = 0;
    }

    function fixture() {
        const dialog = createTemporaryObject(dialogComponent, root);
        verify(dialog !== null);
        dialog.open();
        tryVerify(() => dialog.opened);
        compare(kapsuleManager.refreshCalls, 1);
        return dialog;
    }

    function texts(item) {
        let values = [];
        if (item.visible && typeof item.text === "string")
            values.push(item.text);
        for (const child of item.children || [])
            values = values.concat(texts(child));
        return values;
    }

    function test_serviceChangeReloadsConfig() {
        const dialog = fixture();
        kapsuleManager.configLoading = false;
        kapsuleManager.serviceGeneration++;
        kapsuleManager.dataChanged();
        compare(kapsuleManager.refreshCalls, 2);
        verify(kapsuleManager.configLoading);
        verify(findChild(dialog, "configLoadingLabel").visible);
    }

    function test_loadingAndEmpty() {
        const dialog = fixture();
        const loading = findChild(dialog, "configLoadingLabel");
        const empty = findChild(dialog, "configEmptyLabel");
        const error = findChild(dialog, "configErrorMessage");
        verify(loading && empty && error);
        verify(loading.visible);
        verify(!empty.visible && !error.visible);
        kapsuleManager.configLoading = false;
        tryVerify(() => empty.visible);
        verify(!loading.visible && !error.visible);
    }

    function test_valuesAreDisplayed() {
        const dialog = fixture();
        kapsuleManager.configValues = {"image.remote": "images:fixture", "long.key": "long-value-for-wrap"};
        kapsuleManager.configLoading = false;
        tryCompare(dialog, "configKeys", ["image.remote", "long.key"]);
        tryVerify(() => texts(dialog.contentItem).includes("images:fixture"));
        const shown = texts(dialog.contentItem);
        verify(shown.includes("image.remote"));
        verify(shown.includes("long.key"));
        verify(shown.includes("long-value-for-wrap"));
        verify(!findChild(dialog, "configEmptyLabel").visible);
    }

    function test_errorHidesStaleValuesAndRetry() {
        const dialog = fixture();
        kapsuleManager.configValues = {"stale-key": "stale-value"};
        kapsuleManager.configError = "Simulated error";
        kapsuleManager.configLoading = false;
        const error = findChild(dialog, "configErrorMessage");
        const retry = findChild(dialog, "configRetryButton");
        tryVerify(() => error.visible && retry.visible);
        compare(error.text, "Simulated error");
        verify(!texts(dialog.contentItem).includes("stale-value"));
        verify(!findChild(dialog, "configEmptyLabel").visible);
        retry.clicked();
        compare(kapsuleManager.refreshCalls, 2);
        verify(kapsuleManager.configLoading);
        tryVerify(() => !retry.visible && !error.visible);
        kapsuleManager.configError = "";
        kapsuleManager.configValues = {"fresh-key": "fresh-value"};
        kapsuleManager.configLoading = false;
        tryVerify(() => texts(dialog.contentItem).includes("fresh-value"));
    }
}
