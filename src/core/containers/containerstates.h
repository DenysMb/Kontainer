/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include "containerentry.h"

#include <QString>

/**
 * @brief Mapping between backend-specific status text and ContainerStates.
 *
 * Both engines report state differently (podman prints "Up 2 hours", Kapsule
 * prints "Running"). Keeping the translation in one place lets the UI rely on
 * ContainerStates only.
 */
namespace ContainerStateMapping
{
/// Distrobox/podman human status, e.g. "Up 2 hours" or "Exited (0) 3 days ago".
[[nodiscard]] inline QString fromDistroboxStatus(const QString &status)
{
    const QString lowered = status.toLower();
    if (lowered.contains(QLatin1String("up")) || lowered.contains(QLatin1String("running"))) {
        return QString::fromLatin1(ContainerStates::Running);
    }
    if (lowered.contains(QLatin1String("exited")) || lowered.contains(QLatin1String("created")) || lowered.contains(QLatin1String("stopped"))) {
        return QString::fromLatin1(ContainerStates::Stopped);
    }
    return QString::fromLatin1(ContainerStates::Unknown);
}

/// Kapsule daemon status, e.g. "Running", "Stopped", "Starting".
[[nodiscard]] inline QString fromKapsuleStatus(const QString &status)
{
    if (status.compare(QLatin1String("running"), Qt::CaseInsensitive) == 0) {
        return QString::fromLatin1(ContainerStates::Running);
    }
    if (status.compare(QLatin1String("stopped"), Qt::CaseInsensitive) == 0) {
        return QString::fromLatin1(ContainerStates::Stopped);
    }
    if (status.contains(QLatin1String("start"), Qt::CaseInsensitive)) {
        return QString::fromLatin1(ContainerStates::Starting);
    }
    if (status.contains(QLatin1String("stop"), Qt::CaseInsensitive)) {
        return QString::fromLatin1(ContainerStates::Stopping);
    }
    return QString::fromLatin1(ContainerStates::Unknown);
}
}