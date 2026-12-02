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

class KapsuleDbusClient;

/**
 * @brief ContainerBackend implementation backed by the Kapsule session daemon.
 *
 * Capabilities deliberately exclude the Distrobox-only actions (export, clone,
 * assemble, package install) that Kapsule does not provide. Resource stats are
 * not exposed either: the daemon has no stats endpoint.
 */
class KapsuleManager : public QObject, public ContainerBackend
{
    Q_OBJECT
    Q_PROPERTY(QString schema READ createSchema NOTIFY dataChanged)
    Q_PROPERTY(QString schemaError READ schemaError NOTIFY dataChanged)
    Q_PROPERTY(bool canListImages READ canListImages NOTIFY dataChanged)
    Q_PROPERTY(bool canImportImage READ canImportImage NOTIFY dataChanged)
    Q_PROPERTY(bool canDeleteImage READ canDeleteImage NOTIFY dataChanged)
    Q_PROPERTY(bool canRefreshImage READ canRefreshImage NOTIFY dataChanged)
    Q_PROPERTY(QString imagesJson READ imagesJson NOTIFY dataChanged)
    Q_PROPERTY(QString imagesError READ imagesError NOTIFY dataChanged)
    Q_PROPERTY(bool imagesLoading READ imagesLoading NOTIFY dataChanged)
    Q_PROPERTY(quint64 inventoryRevision READ inventoryRevision NOTIFY dataChanged)
    Q_PROPERTY(bool inventoryReady READ inventoryReady NOTIFY dataChanged)
    Q_PROPERTY(quint64 serviceGeneration READ serviceGeneration NOTIFY dataChanged)
    Q_PROPERTY(QVariantMap configValues READ configValues NOTIFY dataChanged)
    Q_PROPERTY(QString configError READ configError NOTIFY dataChanged)
    Q_PROPERTY(bool configLoading READ configLoading NOTIFY dataChanged)

public:
    explicit KapsuleManager(QObject *parent = nullptr);
    ~KapsuleManager() override;

    [[nodiscard]] QString id() const override;
    [[nodiscard]] bool isAvailable() const override;
    [[nodiscard]] QString version() const override;
    [[nodiscard]] QList<ContainerEntry> containers() const override;
    [[nodiscard]] QStringList supportedActions() const override;

    Q_INVOKABLE QString kapsuleVersion() const;
    Q_INVOKABLE QString kapsulePath() const;

    /// Opens an interactive terminal session for @p name.
    Q_INVOKABLE bool enterContainer(const QString &name);

    /// Whether the named container exists in the last listing.
    Q_INVOKABLE bool containerExists(const QString &name) const;

    /**
     * @brief Creates a container asynchronously.
     *
     * Options are keyed exactly as the daemon's GetCreateSchema describes, so
     * new daemon options work without touching this class.
     */
    Q_INVOKABLE void createContainer(const QString &name, const QString &image, const QVariantMap &options);

    /// Lifecycle operations; completion arrives through operationFinished().
    Q_INVOKABLE void startContainer(const QString &name);
    Q_INVOKABLE void stopContainer(const QString &name);
    Q_INVOKABLE void restartContainer(const QString &name);
    void deleteContainer(const QString &name);
    Q_INVOKABLE void requestDeleteContainer(const QString &name, quint64 expectedRevision);
    [[nodiscard]] quint64 inventoryRevision() const;
    [[nodiscard]] bool inventoryReady() const;
    [[nodiscard]] quint64 serviceGeneration() const;

    /// Parsed create schema as JSON text, forwarded to QML as-is.
    Q_INVOKABLE QString createSchema() const;
    [[nodiscard]] QString schemaError() const;
    Q_INVOKABLE void refresh();
    [[nodiscard]] bool canListImages() const;
    [[nodiscard]] bool canImportImage() const;
    [[nodiscard]] bool canDeleteImage() const;
    [[nodiscard]] bool canRefreshImage() const;
    [[nodiscard]] QString imagesJson() const;
    [[nodiscard]] QString imagesError() const;
    [[nodiscard]] bool imagesLoading() const;
    Q_INVOKABLE void refreshImageList();
    Q_INVOKABLE void importImage(const QString &path, const QString &alias);
    Q_INVOKABLE void deleteImage(const QString &fingerprint);
    Q_INVOKABLE void refreshImage(const QString &image);
    Q_INVOKABLE void refreshAllImages();
    [[nodiscard]] QVariantMap configValues() const;
    [[nodiscard]] QString configError() const;
    [[nodiscard]] bool configLoading() const;
    Q_INVOKABLE void refreshConfig();

Q_SIGNALS:
    void operationFinished(const QString &containerName, const QString &action, bool success, const QString &error);
    void operationIndeterminate(const QString &containerName, const QString &action, const QString &reason);
    void operationMessage(const QString &containerName, const QString &message);
    void dataChanged();

private:
    [[nodiscard]] QStringList cachedNames() const;

    KapsuleDbusClient *m_client;
    QHash<QString, QString> m_restartStages;
};