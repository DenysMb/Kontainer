/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtTest
import "../src/qml/components" as App

TestCase {
    id: root
    name: "ContainerCardStorage"
    when: windowShown
    visible: true
    width: 360
    height: 240

    function i18n(text) { return text; }
    function i18nc(context, text, value) { return value === undefined ? text : text.arg(value); }

    QtObject {
        id: distroBoxManager

        function getDistroColor(image) { return "#416f86"; }
        function getDistroIcon(name) { return "package-x-generic"; }
    }

    Component {
        id: cardComponent

        App.ContainerCard {
            width: root.width
            container: ({name: "dev", backend: "distrobox", image: "fedora:latest", state: "running"})
            supportedActions: ["stats", "stop", "terminal", "manageApplications", "remove"]
            showContainerStatus: true
        }
    }

    function visibleLabel(item, text) {
        if (item.visible && item.text === text)
            return item;
        for (const child of item.children ?? []) {
            const label = visibleLabel(child, text);
            if (label)
                return label;
        }
        return null;
    }

    function test_statusAndStorage() {
        const card = createTemporaryObject(cardComponent, root);
        verify(card);
        verify(visibleLabel(card, "CPU: "));
        verify(!visibleLabel(card, "Disk: "));

        card.storagePending = true;
        const disk = visibleLabel(card, "Disk: ");
        verify(disk);
        verify(visibleLabel(disk.parent, "---"));
        verify(!visibleLabel(card, "unavailable"));

        card.showContainerStatus = false;
        verify(!visibleLabel(card, "Disk: "));
        card.showContainerStatus = true;

        card.storagePending = false;
        verify(!visibleLabel(card, "Disk: "));
        card.storage = {writable: "0 B", total: "1 GiB"};
        verify(visibleLabel(card, "Disk: "));
        verify(visibleLabel(card, "0 B"));
        verify(visibleLabel(card, "Including base image: 1 GiB"));

        card.storage = {writable: "0 B", total: ""};
        verify(visibleLabel(card, "0 B"));
        verify(!visibleLabel(card, "Including base image: 1 GiB"));

        card.storage = {writable: "", total: ""};
        verify(visibleLabel(card, "unavailable"));

        card.showContainerStatus = false;
        verify(!visibleLabel(card, "Disk: "));
        verify(!visibleLabel(card, "CPU: "));

        card.showContainerStatus = true;
        card.container = {name: "dev", backend: "kapsule", image: "fedora:latest", state: "running"};
        card.supportedActions = ["stop", "terminal"];
        verify(!visibleLabel(card, "Disk: "));
        verify(!visibleLabel(card, "CPU: "));
    }

    function test_diskFollowsRam() {
        const card = createTemporaryObject(cardComponent, root, {
            width: 540,
            stats: {cpuPercent: "0.30%", memUsage: "128 MiB / 4 GiB", netIo: "5 MB / 2 MB", blockIo: "8 MB / 4 MB", pids: "17"},
            storage: {writable: "1.5 GiB", total: "6 GiB"}
        });
        verify(card);
        const cpu = visibleLabel(card, "CPU: ");
        const ram = visibleLabel(card, "RAM: ");
        const disk = visibleLabel(card, "Disk: ");
        const ramValue = visibleLabel(card, "128 MiB / 4 GiB");
        const diskValue = visibleLabel(card, "1.5 GiB");
        verify(cpu && ram && disk && ramValue && diskValue);
        tryVerify(() => disk.mapToItem(card, 0, 0).x > ram.mapToItem(card, 0, 0).x);
        compare(disk.mapToItem(card, 0, 0).y, cpu.mapToItem(card, 0, 0).y);
        compare(disk.opacity, ram.opacity);
        compare(disk.font.bold, ram.font.bold);
        compare(diskValue.font.bold, ramValue.font.bold);
        const diskIo = visibleLabel(card, "Disk I/O: ");
        verify(diskIo);
        verify(visibleLabel(diskIo.parent, "8MB/4MB"));

        card.width = 300;
        tryVerify(() => disk.mapToItem(card, 0, 0).y > cpu.mapToItem(card, 0, 0).y);
        verify(diskValue.mapToItem(card, diskValue.width, 0).x <= card.width);
    }
}
