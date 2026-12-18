import QtQuick
import QtTest
import "../src/qml/components" as App

TestCase {
    id: root
    name: "MainGlobalDrawer"
    when: windowShown
    width: 800
    height: 600

    function i18n(text) { return text; }

    Component {
        id: drawerComponent
        App.MainGlobalDrawer {}
    }

    function test_menuHasNoKapsuleManagement() {
        const drawer = createTemporaryObject(drawerComponent, root, {
            canCreateDistrobox: true,
            canCreateKapsule: true
        });
        verify(drawer !== null);
        const actions = drawer.actions;
        compare(actions[0].text, "Create Container…");
        compare(actions[1].text, "Create Distrobox Shortcut…");
        verify(actions[2].separator);
        compare(actions[3].text, "Show Container Icons");
        for (const action of actions)
            verify(!action.text.includes("Manage Kapsule"));
    }
}
