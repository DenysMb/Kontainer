/*
    SPDX-License-Identifier: GPL-3.0-or-later
*/
import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../src/qml" as App

TestCase {
    id: root
    name: "RemoveDialog"
    when: windowShown
    width: 700
    height: 500

    function i18n(text, value) {
        return value === undefined ? text : text.replace("%1", value);
    }

    Component {
        id: dialogComponent
        App.DistroboxRemoveDialog {
            mainPage: root
        }
    }

    Component {
        id: signalSpyComponent
        SignalSpy { signalName: "removeRequested" }
    }

    function visibleTexts(item) {
        let values = [];
        if (item.visible && typeof item.text === "string" && item.text.length > 0)
            values.push(item.text);
        for (const child of item.children || [])
            values = values.concat(visibleTexts(child));
        return values;
    }

    function createFixture(backend, name) {
        const dialog = createTemporaryObject(dialogComponent, root, { backendId: backend, containerName: name });
        verify(dialog !== null);
        const spy = createTemporaryObject(signalSpyComponent, root, { target: dialog });
        verify(spy !== null && spy.valid);
        dialog.open();
        tryVerify(() => dialog.visible);
        return { dialog: dialog, spy: spy };
    }

    function test_accept_data() {
        return [
            { tag: "distrobox", backend: "distrobox" },
            { tag: "kapsule", backend: "kapsule" }
        ];
    }

    function test_accept(data) {
        const fixture = createFixture(data.backend, "fixture-container");
        fixture.dialog.accept();
        compare(fixture.spy.count, 1);
        compare(fixture.spy.signalArguments[0][0], data.backend);
        compare(fixture.spy.signalArguments[0][1], "fixture-container");
    }

    function test_cancel_data() { return test_accept_data(); }

    function test_cancel(data) {
        const fixture = createFixture(data.backend, "fixture-container");
        fixture.dialog.reject();
        compare(fixture.spy.count, 0);
    }

    function test_emptyName_data() { return test_accept_data(); }

    function test_emptyName(data) {
        const fixture = createFixture(data.backend, "");
        fixture.dialog.accept();
        compare(fixture.spy.count, 0);
    }

    function test_kapsuleWarning() {
        const fixture = createFixture("kapsule", "fixture-container");
        const texts = visibleTexts(fixture.dialog.contentItem).join(" ");
        verify(texts.includes("Incus"), "Kapsule must warn about Incus instances");
        verify(texts.includes("fixture-container"), "The selected container must be identified");
        verify(texts.includes("cannot be undone"), "The destructive action must be explained");
    }

    function test_distroboxDoesNotShowKapsuleWarning() {
        const fixture = createFixture("distrobox", "fixture-container");
        const texts = visibleTexts(fixture.dialog.contentItem).join(" ");
        verify(!texts.includes("Incus"));
        verify(texts.includes("fixture-container"));
    }

    function test_runningKapsuleCannotBeRemoved() {
        const fixture = createFixture("kapsule", "fixture-container");
        fixture.dialog.containerState = "running";
        const texts = visibleTexts(fixture.dialog.contentItem).join(" ");
        verify(texts.includes("running"));
        verify(texts.includes("Stop"));
        compare(fixture.dialog.standardButtons, Kirigami.Dialog.Ok);
        fixture.dialog.accept();
        compare(fixture.spy.count, 0);
    }

    function test_runningDistroboxStillShowsConfirmation() {
        const fixture = createFixture("distrobox", "fixture-container");
        fixture.dialog.containerState = "running";
        fixture.dialog.accept();
        compare(fixture.spy.count, 1);
    }
}
