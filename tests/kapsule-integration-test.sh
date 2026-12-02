#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Exercises the Kapsule backend against tests/kapsule-mock.py on a private bus,
# so no real kapsule-daemon is needed and the host is never touched.
#
# Requires: dbus-daemon, gdbus, python3 with Gio, and a built tree containing
# build/bin/containertest (for the unit tests) plus build/bin/kontainer.
#
# Usage: bash tests/kapsule-integration-test.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-${REPO_ROOT}/build}"
MOCK="${REPO_ROOT}/tests/kapsule-mock.py"
FAILURES=0

cleanup() {
    set +e
    [[ -n "${MOCK_PID:-}" ]] && kill "${MOCK_PID}" 2>/dev/null
    [[ -n "${BUS_PID:-}" ]] && kill "${BUS_PID}" 2>/dev/null
}
trap cleanup EXIT

report() {
    local status=$1
    local message=$2
    if [[ "${status}" == "ok" ]]; then
        printf '  PASS  %s\n' "${message}"
    else
        printf '  FAIL  %s\n' "${message}"
        FAILURES=$((FAILURES + 1))
    fi
}

require() {
    command -v "$1" >/dev/null 2>&1 || {
        printf 'missing dependency: %s\n' "$1" >&2
        exit 1
    }
}

require dbus-daemon
require gdbus
require python3

printf 'Unit tests\n'
if ctest --test-dir "${BUILD_DIR}" --output-on-failure >/tmp/kapsule-unit.log 2>&1; then
    report ok "unit tests (ctest)"
else
    report fail "unit tests (ctest)"
    sed 's/^/        /' /tmp/kapsule-unit.log | tail -20
fi

printf 'Starting a private bus\n'
BUS_ADDR_FILE="$(mktemp)"
dbus-daemon --session --fork --address="unix:path=${BUS_ADDR_FILE}.sock" --print-address >"${BUS_ADDR_FILE}"
BUS_ADDRESS="$(head -n1 "${BUS_ADDR_FILE}")"
export DBUS_SYSTEM_BUS_ADDRESS="${BUS_ADDRESS}"
# dbus-daemon --fork already daemonised; the pid is only needed for cleanup.
BUS_PID="$(pgrep -f "unix:path=${BUS_ADDR_FILE}.sock" | head -n1 || true)"

KAPSULE_MOCK_ADDRESS="${BUS_ADDRESS}" python3 "${MOCK}" >/tmp/kapsule-mock.log 2>&1 &
MOCK_PID=$!
sleep 1.5

call() {
    gdbus call --address "${BUS_ADDRESS}" --dest org.kde.kapsule --object-path /org/kde/kapsule --method "$1" "${@:2}"
}

printf 'Daemon surface\n'
if call org.kde.kapsule.Manager.ListContainers | grep -q "dev"; then
    report ok "ListContainers returns the seeded containers"
else
    report fail "ListContainers returns the seeded containers"
fi

if call org.kde.kapsule.Manager.GetCreateSchema | grep -q "custom_mounts"; then
    report ok "GetCreateSchema exposes custom_mounts"
else
    report fail "GetCreateSchema exposes custom_mounts"
fi

printf 'Lifecycle through D-Bus\n'
if call org.kde.kapsule.Manager.CreateContainer "probe" "images:archlinux" "{}" | grep -q "objectpath"; then
    report ok "CreateContainer returns an operation path"
else
    report fail "CreateContainer returns an operation path"
fi
sleep 1.5

if call org.kde.kapsule.Manager.ListContainers | grep -q "probe"; then
    report ok "created container appears in the listing"
else
    report fail "created container appears in the listing"
fi

call org.kde.kapsule.Manager.StopContainer "probe" true >/dev/null
sleep 1.5
if call org.kde.kapsule.Manager.ListContainers | grep -q "'probe', 'Stopped'"; then
    report ok "StopContainer stops the container"
else
    report fail "StopContainer stops the container"
fi

call org.kde.kapsule.Manager.DeleteContainer "probe" true >/dev/null
sleep 1.5
if call org.kde.kapsule.Manager.ListContainers | grep -q "probe"; then
    report fail "DeleteContainer removes the container"
else
    report ok "DeleteContainer removes the container"
fi

printf 'Application smoke run\n'
if [[ -x "${BUILD_DIR}/bin/kontainer" ]]; then
    timeout 8 "${BUILD_DIR}/bin/kontainer" >/tmp/kapsule-app.log 2>&1 || true
    if grep -qiE "error|failed to load|is not a type" /tmp/kapsule-app.log; then
        report fail "app starts without QML errors"
        sed 's/^/        /' /tmp/kapsule-app.log | head -20
    else
        report ok "app starts without QML errors"
    fi
else
    report fail "build/bin/kontainer exists (build the project first)"
fi

printf '\n'
if [[ "${FAILURES}" -eq 0 ]]; then
    printf 'All Kapsule integration checks passed.\n'
else
    printf '%d check(s) failed.\n' "${FAILURES}"
    exit 1
fi