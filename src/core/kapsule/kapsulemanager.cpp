/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "kapsulemanager.h"

#include "containers/containeractions.h"
#include "kapsuledbusclient.h"
#include "terminallauncher.h"

#include <KShell>
#include <QStandardPaths>

using namespace Qt::Literals::StringLiterals;

KapsuleManager::KapsuleManager(QObject *parent)
    : QObject(parent)
    , m_client(new KapsuleDbusClient(this))
{
    connect(m_client, &KapsuleDbusClient::operationFinished, this, [this](const QString &name, const QString &action, bool success, const QString &error) {
        const auto stage = m_restartStages.constFind(name);
        if (stage == m_restartStages.cend() || *stage != action) {
            Q_EMIT operationFinished(name, action, success, error);
            return;
        }
        if (action == QLatin1String(KapsuleDbusClient::StopAction) && success) {
            m_restartStages[name] = QLatin1String(KapsuleDbusClient::StartAction);
            m_client->startContainer(name);
            return;
        }
        m_restartStages.remove(name);
        QString resultError = error;
        if (!success && action == QLatin1String(KapsuleDbusClient::StartAction)) {
            resultError = error.isEmpty() ? QStringLiteral("The container was stopped but could not be started.")
                                          : QStringLiteral("The container was stopped but could not be started: %1").arg(error);
        }
        Q_EMIT operationFinished(name, QString::fromLatin1(ContainerActions::Restart), success, resultError);
    });
    connect(m_client, &KapsuleDbusClient::operationIndeterminate, this, [this](const QString &name, const QString &action, const QString &reason) {
        const auto stage = m_restartStages.constFind(name);
        const QString reportedAction = stage != m_restartStages.cend() && *stage == action ? QString::fromLatin1(ContainerActions::Restart) : action;
        Q_EMIT operationIndeterminate(name, reportedAction, reason);
    });
    connect(m_client, &KapsuleDbusClient::operationMessage, this, &KapsuleManager::operationMessage);
    connect(m_client, &KapsuleDbusClient::dataChanged, this, &KapsuleManager::dataChanged);
}

KapsuleManager::~KapsuleManager() = default;

QString KapsuleManager::id() const
{
    return QString::fromLatin1(ContainerBackendIds::Kapsule);
}

bool KapsuleManager::isAvailable() const
{
    return m_client->isServiceAvailable();
}

QString KapsuleManager::version() const
{
    return m_client->version();
}

QList<ContainerEntry> KapsuleManager::containers() const
{
    return m_client->listContainers();
}

QStringList KapsuleManager::supportedActions() const
{
    return {
        QString::fromLatin1(ContainerActions::Start),
        QString::fromLatin1(ContainerActions::Stop),
        QString::fromLatin1(ContainerActions::Restart),
        QString::fromLatin1(ContainerActions::Remove),
        QString::fromLatin1(ContainerActions::Terminal),
        QString::fromLatin1(ContainerActions::Create),
    };
}

QString KapsuleManager::kapsuleVersion() const
{
    return m_client->version();
}

QString KapsuleManager::kapsulePath() const
{
    return QStandardPaths::findExecutable(QStringLiteral("kapsule"));
}

bool KapsuleManager::enterContainer(const QString &name)
{
    const QString command = u"kapsule enter %1"_s.arg(KShell::quoteArg(name));
    return TerminalLauncher::launch(command, QString(), this);
}

bool KapsuleManager::containerExists(const QString &name) const
{
    return cachedNames().contains(name);
}

void KapsuleManager::createContainer(const QString &name, const QString &image, const QVariantMap &options)
{
    m_client->createContainer(name, image, options);
}

void KapsuleManager::startContainer(const QString &name)
{
    m_client->startContainer(name);
}

void KapsuleManager::stopContainer(const QString &name)
{
    m_client->stopContainer(name);
}

void KapsuleManager::restartContainer(const QString &name)
{
    if (m_restartStages.contains(name)) {
        return;
    }
    m_restartStages.insert(name, QLatin1String(KapsuleDbusClient::StopAction));
    m_client->stopContainer(name);
}

void KapsuleManager::deleteContainer(const QString &name)
{
    m_client->deleteContainer(name, false);
}

quint64 KapsuleManager::inventoryRevision() const
{
    return m_client->inventoryRevision();
}

bool KapsuleManager::inventoryReady() const
{
    return m_client->inventoryReady();
}

quint64 KapsuleManager::serviceGeneration() const
{
    return m_client->serviceGeneration();
}

void KapsuleManager::requestDeleteContainer(const QString &name, quint64 expectedRevision)
{
    if (!inventoryReady() || inventoryRevision() != expectedRevision || !containerExists(name)) {
        Q_EMIT operationFinished(name,
                                 QString::fromLatin1(ContainerActions::Remove),
                                 false,
                                 QStringLiteral("The Kapsule list changed. Review the container and confirm removal again."));
        return;
    }
    deleteContainer(name);
}

QString KapsuleManager::createSchema() const
{
    return m_client->createSchema();
}

QString KapsuleManager::schemaError() const
{
    return m_client->schemaError();
}

void KapsuleManager::refresh()
{
    m_client->refresh();
}

bool KapsuleManager::canListImages() const
{
    return m_client->supportsImageMethod(QStringLiteral("ListImages"));
}

bool KapsuleManager::canImportImage() const
{
    return m_client->supportsImageMethod(QStringLiteral("ImportImage"));
}

bool KapsuleManager::canDeleteImage() const
{
    return m_client->supportsImageMethod(QStringLiteral("DeleteImage"));
}

bool KapsuleManager::canRefreshImage() const
{
    return m_client->supportsImageMethod(QStringLiteral("RefreshImages"));
}

QString KapsuleManager::imagesJson() const
{
    return m_client->imagesJson();
}

QString KapsuleManager::imagesError() const
{
    return m_client->imagesError();
}

bool KapsuleManager::imagesLoading() const
{
    return m_client->imagesLoading();
}

void KapsuleManager::refreshImageList()
{
    m_client->refreshImageList();
}

void KapsuleManager::importImage(const QString &path, const QString &alias)
{
    m_client->importImage(path, alias);
}

void KapsuleManager::deleteImage(const QString &fingerprint)
{
    m_client->deleteImage(fingerprint);
}

void KapsuleManager::refreshImage(const QString &image)
{
    m_client->refreshImage(image);
}

void KapsuleManager::refreshAllImages()
{
    m_client->refreshAllImages();
}

QVariantMap KapsuleManager::configValues() const
{
    return m_client->configValues();
}

QString KapsuleManager::configError() const
{
    return m_client->configError();
}

bool KapsuleManager::configLoading() const
{
    return m_client->configLoading();
}

void KapsuleManager::refreshConfig()
{
    m_client->refreshConfig();
}

QStringList KapsuleManager::cachedNames() const
{
    QStringList names;
    const auto entries = containers();
    names.reserve(entries.size());
    for (const ContainerEntry &entry : entries) {
        names.append(entry.name);
    }
    return names;
}