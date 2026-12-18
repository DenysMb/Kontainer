/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include <QDateTime>
#include <QList>
#include <QString>
#include <QVariantMap>

#include "containeractions.h"

namespace ContainerBackendIds
{
inline constexpr auto Distrobox = "distrobox";
inline constexpr auto Kapsule = "kapsule";
}

namespace ContainerStates
{
inline constexpr auto Running = "running";
inline constexpr auto Stopped = "stopped";
inline constexpr auto Starting = "starting";
inline constexpr auto Stopping = "stopping";
inline constexpr auto Unknown = "unknown";
}

/**
 * @brief A container reported by any backend, normalized for the UI.
 *
 * The backend fills @c state from its own vocabulary so consumers never have
 * to parse human readable status text.
 */
struct ContainerEntry {
    QString name;
    QString image;
    QString backend;
    QString state = QString::fromLatin1(ContainerStates::Unknown);
    QString status;
    QString mode;
    QDateTime created;
    QVariantMap extra;

    /// Key that stays unique even when two backends expose the same name.
    [[nodiscard]] QString key() const
    {
        return backend + QLatin1Char(':') + name;
    }

    [[nodiscard]] QVariantMap toVariantMap() const
    {
        QVariantMap map = extra;
        map[QStringLiteral("name")] = name;
        map[QStringLiteral("image")] = image;
        map[QStringLiteral("backend")] = backend;
        map[QStringLiteral("state")] = state;
        map[QStringLiteral("status")] = status;
        map[QStringLiteral("mode")] = mode;
        map[QStringLiteral("created")] = created;
        map[QStringLiteral("key")] = key();
        return map;
    }
};