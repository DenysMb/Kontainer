#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
"""Kapsule daemon mock for Kontainer integration tests.

Replicates the D-Bus surface observed on a real kapsule-daemon 0.2.1:
org.kde.kapsule.Manager on the system bus, plus per-operation objects that emit
Completed(success, error) and Message(type, message, indent).

Usage:
    dbus-run-session -- python3 tests/kapsule-mock.py
    G_BUS_TYPE=system ...            (default: session, which the app can reach)

The mock always registers on the bus chosen by G_BUS_TYPE so a session-bus run
can be exercised on machines where starting a private system bus is awkward.
"""

from __future__ import annotations

import json
import os
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

BUS_NAME = "org.kde.kapsule"
MANAGER_PATH = "/org/kde/kapsule"
OPERATION_PATH = "/org/kde/kapsule/operations"

XML = """
<node>
  <interface name="org.kde.kapsule.Manager">
    <method name="ListContainers">
      <arg type="a(sssss)" direction="out"/>
    </method>
    <method name="GetContainerInfo">
      <arg type="s" direction="in"/>
      <arg type="(sssss)" direction="out"/>
    </method>
    <method name="GetCreateSchema">
      <arg type="s" direction="out"/>
    </method>
    <method name="GetConfig">
      <arg type="a{ss}" direction="out"/>
    </method>
    <method name="CreateContainer">
      <arg type="s" direction="in"/>
      <arg type="s" direction="in"/>
      <arg type="a{sv}" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
    <method name="StartContainer">
      <arg type="s" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
    <method name="StopContainer">
      <arg type="s" direction="in"/>
      <arg type="b" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
    <method name="DeleteContainer">
      <arg type="s" direction="in"/>
      <arg type="b" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
    <method name="ListOperations">
      <arg type="ao" direction="out"/>
    </method>
    <property name="Version" type="s" access="read"/>
    <signal name="ContainersChanged"/>
  </interface>
  <interface name="org.kde.kapsule.Operation">
    <property name="Id" type="s" access="read"/>
    <property name="Type" type="s" access="read"/>
    <property name="Target" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <signal name="Message">
      <arg type="i"/>
      <arg type="s"/>
      <arg type="i"/>
    </signal>
    <signal name="Completed">
      <arg type="b"/>
      <arg type="s"/>
    </signal>
  </interface>
</node>
"""

SCHEMA = {
    "version": 1,
    "sections": [
        {
            "id": "dbus",
            "title": "D-Bus Integration",
            "options": [
                {"key": "session_mode", "type": "boolean", "title": "Session Mode",
                 "description": "Container gets its own D-Bus session bus", "default": False},
                {"key": "dbus_mux", "type": "boolean", "title": "D-Bus Multiplexer",
                 "description": "Enable D-Bus multiplexer (implies Session Mode)",
                 "default": False, "requires": {"session_mode": True}},
            ],
        },
        {
            "id": "mounts",
            "title": "Host Mounts",
            "options": [
                {"key": "host_rootfs", "type": "boolean", "title": "Mount Host Filesystem",
                 "description": "Mount entire host rootfs at /.kapsule/host", "default": True},
                {"key": "mount_home", "type": "boolean", "title": "Mount Home Directory",
                 "description": "Mount the user's home directory", "default": True},
                {"key": "custom_mounts", "type": "array", "title": "Additional Mounts",
                 "description": "Extra host directories to mount",
                 "items": {"type": "string", "format": "directory-path"}, "default": []},
            ],
        },
    ],
}

FAIL_CREATE = os.environ.get("KAPSULE_MOCK_FAIL_CREATE", "") not in ("", "0")

containers: list[tuple[str, str, str, str, str]] = [
    ("dev", "Running", "Arch Linux amd64 (20251120_06:51)", "2026-11-20T10:12:01.763553+00:00", "Default"),
    ("gaming", "Stopped", "Fedora 41 amd64 (20251119_02:11)", "2026-11-21T08:03:41.113253+00:00", "Session"),
]
operations: dict[int, str] = {}
next_operation = 0


class OperationObject:
    """A single operation object exporting org.kde.kapsule.Operation."""

    def __init__(self, index: int, kind: str, target: str) -> None:
        self.index = index
        self.kind = kind
        self.target = target
        self.path = f"{OPERATION_PATH}/{index}"
        self.status = "running"
        self.connection = None
        self.registration_id = None
        node_info = Gio.DBusNodeInfo.new_for_xml(XML)
        self.iface_info = node_info.lookup_interface("org.kde.kapsule.Operation")

    def register(self, connection) -> None:
        self.connection = connection
        self.registration_id = connection.register_object(self.path, self.iface_info, self.handle_call, None, None)

    def handle_call(self, conn, sender, path, iface, method, params, invocation):
        invocation.return_error_literal(Gio.dbus_error_quark(), Gio.DBusError.UNKNOWN_METHOD, method)

    def emit_message(self, text: str) -> None:
        if not self.connection:
            return
        self.connection.emit_signal(
            None, self.path, "org.kde.kapsule.Operation", "Message",
            GLib.Variant("(isi)", (0, text, 1)),
        )

    def complete(self, success: bool, error: str = "") -> None:
        self.status = "completed" if success else "failed"
        if self.connection:
            self.connection.emit_signal(
                None, self.path, "org.kde.kapsule.Operation", "Completed",
                GLib.Variant("(bs)", (success, error)),
            )
            if self.registration_id is not None:
                self.connection.unregister_object(self.registration_id)
                self.registration_id = None
        operations.pop(self.index, None)


class ManagerObject:
    def __init__(self) -> None:
        node_info = Gio.DBusNodeInfo.new_for_xml(XML)
        self.iface_info = node_info.lookup_interface("org.kde.kapsule.Manager")
        self.connection = None

    def register(self, connection) -> None:
        self.connection = connection
        connection.register_object(MANAGER_PATH, self.iface_info, self.handle_call, self.handle_get, None)

    def handle_get(self, conn, sender, path, iface, prop):
        if prop == "Version":
            return GLib.Variant("s", "0.2.1-mock")
        raise KeyError(prop)

    def handle_call(self, conn, sender, path, iface, method, params, invocation):
        if method == "ListContainers":
            invocation.return_value(GLib.Variant("(a(sssss))", (containers,)))
        elif method == "GetContainerInfo":
            (name,) = params.unpack()
            match = next((c for c in containers if c[0] == name), None)
            if match is None:
                invocation.return_dbus_error("org.kde.kapsule.Error.NotFound", f"no container {name}")
                return
            invocation.return_value(GLib.Variant("((sssss))", (match,)))
        elif method == "GetCreateSchema":
            invocation.return_value(GLib.Variant("(s)", (json.dumps(SCHEMA),)))
        elif method == "GetConfig":
            invocation.return_value(GLib.Variant("(a{ss})", ({"default_image": "images:archlinux"},)))
        elif method == "ListOperations":
            invocation.return_value(GLib.Variant("(ao)", ([f"{OPERATION_PATH}/{i}" for i in operations],)))
        elif method in ("CreateContainer", "StartContainer", "StopContainer", "DeleteContainer"):
            self.start_operation(method, params, invocation)
        else:
            invocation.return_error_literal(Gio.dbus_error_quark(), Gio.DBusError.UNKNOWN_METHOD, method)

    def start_operation(self, method: str, params, invocation) -> None:
        global next_operation
        next_operation += 1
        index = next_operation
        target = params.unpack()[0]
        kind = {
            "CreateContainer": "create",
            "StartContainer": "start",
            "StopContainer": "stop",
            "DeleteContainer": "delete",
        }[method]

        operation = OperationObject(index, kind, target)
        operations[index] = kind
        operation.register(self.connection)
        invocation.return_value(GLib.Variant("(o)", (operation.path,)))

        failed_error = self.run_mock_effect(method, params, operation)
        if failed_error is not None:
            GLib.timeout_add(500, lambda: self.complete_with(operation, False, failed_error))
        else:
            GLib.timeout_add(600, lambda: self.finish_operation(operation))

    def run_mock_effect(self, method: str, params, operation: OperationObject) -> str | None:
        """Applies the state change; returns False when the operation will fail.

        A failing operation still returns a valid object path, exactly like the
        real daemon, and reports the error later through Completed(False, ...).
        The object must be registered before that happens, so failing modes
        register first and complete asynchronously.
        """
        args = params.unpack()
        name = args[0]
        if method == "CreateContainer":
            if FAIL_CREATE:
                return "Creation failed: simulated image error"
            image = args[1] or "images:archlinux"
            containers.append((name, "Running", f"{image} amd64 (mock)", "2026-11-29T21:12:01.763553+00:00", "Default"))
            operation.emit_message(f"Creating container: {name}")
            return None
        if method == "StartContainer":
            update_state(name, "Running")
            operation.emit_message(f"Starting {name}")
            return None
        if method == "StopContainer":
            update_state(name, "Stopped")
            operation.emit_message(f"Stopping {name}")
            return None
        if method == "DeleteContainer":
            remove_container(name)
            operation.emit_message(f"Container '{name}' removed successfully")
            return None
        return "Unknown operation"

    def complete_with(self, operation: OperationObject, success: bool, error: str) -> bool:
        operation.complete(success, error)
        if self.connection:
            self.connection.emit_signal(None, MANAGER_PATH, "org.kde.kapsule.Manager", "ContainersChanged", None)
        return False

    def finish_operation(self, operation: OperationObject) -> bool:
        operation.complete(True, "")
        if self.connection:
            self.connection.emit_signal(None, MANAGER_PATH, "org.kde.kapsule.Manager", "ContainersChanged", None)
        return False


def remove_container(name: str) -> None:
    global containers
    containers = [c for c in containers if c[0] != name]


def update_state(name: str, state: str) -> None:
    global containers
    containers = [(n, state if n == name else s, i, cr, m) for (n, s, i, cr, m) in containers]


MANAGER = ManagerObject()


def open_bus():
    """Connects to KAPSULE_MOCK_ADDRESS when given, else a well-known bus."""
    address = os.environ.get("KAPSULE_MOCK_ADDRESS")
    if address:
        return Gio.DBusConnection.new_for_address_sync(
            address,
            Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION,
            None,
            None,
        )
    bus_type = Gio.BusType.SYSTEM if os.environ.get("KAPSULE_MOCK_BUS") == "system" else Gio.BusType.SESSION
    return Gio.bus_get_sync(bus_type, None)


def main() -> int:
    connection = open_bus()
    MANAGER.register(connection)

    Gio.bus_own_name_on_connection(
        connection, BUS_NAME, Gio.BusNameOwnerFlags.NONE, None, None
    )
    print(f"kapsule-mock listening on {BUS_NAME}", flush=True)
    GLib.MainLoop().run()
    return 0


if __name__ == "__main__":
    sys.exit(main())