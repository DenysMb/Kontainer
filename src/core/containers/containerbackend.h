/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include "containerentry.h"

#include <QList>
#include <QString>
#include <QStringList>

/**
 * @brief Contract every container engine implementation must satisfy.
 *
 * Backends only expose read operations and capability reporting here. Lifecycle
 * operations stay on the concrete implementations because their semantics
 * differ (synchronous commands versus D-Bus operations with progress).
 */
class ContainerBackend
{
public:
    virtual ~ContainerBackend() = default;

    /// Stable identifier, one of ContainerBackendIds.
    [[nodiscard]] virtual QString id() const = 0;

    /// Whether the engine needed by this backend is usable right now.
    [[nodiscard]] virtual bool isAvailable() const = 0;

    /// Engine version for display, empty when unknown.
    [[nodiscard]] virtual QString version() const = 0;

    /// Containers managed by this backend.
    [[nodiscard]] virtual QList<ContainerEntry> containers() const = 0;

    /// Actions from ContainerActions this backend supports.
    [[nodiscard]] virtual QStringList supportedActions() const = 0;

    [[nodiscard]] bool supports(const QString &action) const
    {
        return supportedActions().contains(action);
    }
};