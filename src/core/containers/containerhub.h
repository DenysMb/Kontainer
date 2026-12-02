/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include "containers/containerbackend.h"

#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

/**
 * @brief Single entry point the UI uses to query every container backend.
 *
 * Backends are registered by the application shell. The hub never decides
 * which backend an action belongs to on its own; it exposes capability maps so
 * QML can route a user gesture to the right concrete manager.
 */
class ContainerHub : public QObject
{
    Q_OBJECT

public:
    explicit ContainerHub(QObject *parent = nullptr);

    /// Registers a backend. Ownership stays with the caller.
    void registerBackend(ContainerBackend *backend);

    /// Backend identifier for keys such as "distrobox:dev".
    static QString keyFor(const QString &backendId, const QString &name);

    /// True when at least one registered backend is usable.
    [[nodiscard]] bool hasAvailableBackend() const;

    /// Backend ids that are currently usable.
    Q_INVOKABLE QStringList availableBackends() const;

    /// Union of containers from every available backend, as QML maps.
    Q_INVOKABLE QVariantList containers() const;
    Q_INVOKABLE QVariantList containersForBackend(const QString &backendId) const;

    /// Capability map: { "distrobox": ["start", ...], "kapsule": [...] }.
    Q_INVOKABLE QVariantMap backendCapabilities() const;
    Q_INVOKABLE QVariantMap capabilitiesForBackend(const QString &backendId) const;

    /// Full backend descriptor for badges and empty states.
    Q_INVOKABLE QVariantList backendInfo() const;

    /// True when @p backendId advertises @p action.
    Q_INVOKABLE bool supports(const QString &backendId, const QString &action) const;

Q_SIGNALS:
    /// Emitted after an operation changed backend state and listings are stale.
    void containersChanged();

private:
    [[nodiscard]] ContainerBackend *backend(const QString &backendId) const;

    QHash<QString, ContainerBackend *> m_backends;
};