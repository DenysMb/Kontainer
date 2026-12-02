/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "containerhub.h"

#include <QVariantList>

using namespace Qt::Literals::StringLiterals;

ContainerHub::ContainerHub(QObject *parent)
    : QObject(parent)
{
}

void ContainerHub::registerBackend(ContainerBackend *backend)
{
    if (!backend) {
        return;
    }
    m_backends.insert(backend->id(), backend);
}

QString ContainerHub::keyFor(const QString &backendId, const QString &name)
{
    return backendId + QLatin1Char(':') + name;
}

bool ContainerHub::hasAvailableBackend() const
{
    for (const ContainerBackend *backend : std::as_const(m_backends)) {
        if (backend->isAvailable()) {
            return true;
        }
    }
    return false;
}

QStringList ContainerHub::availableBackends() const
{
    QStringList ids;
    for (const ContainerBackend *backend : std::as_const(m_backends)) {
        if (backend->isAvailable()) {
            ids.append(backend->id());
        }
    }
    ids.sort();
    return ids;
}

QVariantList ContainerHub::containers() const
{
    QVariantList result;
    for (const ContainerBackend *backend : std::as_const(m_backends)) {
        if (!backend->isAvailable()) {
            continue;
        }
        const auto entries = backend->containers();
        for (const ContainerEntry &entry : entries) {
            result.append(entry.toVariantMap());
        }
    }
    return result;
}

QVariantList ContainerHub::containersForBackend(const QString &backendId) const
{
    QVariantList result;
    const auto *selected = backend(backendId);
    if (selected && selected->isAvailable()) {
        for (const auto &entry : selected->containers()) {
            result.append(entry.toVariantMap());
        }
    }
    return result;
}

QVariantMap ContainerHub::capabilitiesForBackend(const QString &backendId) const
{
    QVariantMap result;
    const auto *selected = backend(backendId);
    if (selected && selected->isAvailable()) {
        result.insert(backendId, selected->supportedActions());
    }
    return result;
}

QVariantMap ContainerHub::backendCapabilities() const
{
    QVariantMap capabilities;
    for (const ContainerBackend *backend : std::as_const(m_backends)) {
        if (backend->isAvailable()) {
            capabilities.insert(backend->id(), backend->supportedActions());
        }
    }
    return capabilities;
}

QVariantList ContainerHub::backendInfo() const
{
    QVariantList info;
    for (const ContainerBackend *backend : std::as_const(m_backends)) {
        QVariantMap entry;
        entry[u"id"_s] = backend->id();
        entry[u"available"_s] = backend->isAvailable();
        entry[u"version"_s] = backend->version();
        entry[u"actions"_s] = backend->supportedActions();
        info.append(entry);
    }
    return info;
}

bool ContainerHub::supports(const QString &backendId, const QString &action) const
{
    const ContainerBackend *backend = this->backend(backendId);
    return backend && backend->isAvailable() && backend->supports(action);
}

ContainerBackend *ContainerHub::backend(const QString &backendId) const
{
    return m_backends.value(backendId, nullptr);
}