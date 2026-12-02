/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include "containers/containerentry.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QHash>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

/**
 * @brief Thin client for the Kapsule system D-Bus API.
 *
 * Talks to org.kde.kapsule.Manager on the system bus. Manager methods that
 * start long-running work return an operation object path immediately; the
 * daemon then emits org.kde.kapsule.Operation.Completed(success, error) on that
 * path. This client subscribes to that signal per operation and reports the
 * outcome exactly once.
 */
class KapsuleDbusClient : public QObject
{
    Q_OBJECT

public:
    static constexpr auto Service = "org.kde.kapsule";
    static constexpr auto ManagerPath = "/org/kde/kapsule";
    static constexpr auto ManagerInterface = "org.kde.kapsule.Manager";
    static constexpr auto OperationInterface = "org.kde.kapsule.Operation";

    static constexpr auto CreateAction = "create";
    static constexpr auto StartAction = "start";
    static constexpr auto StopAction = "stop";
    static constexpr auto RemoveAction = "remove";

    explicit KapsuleDbusClient(QObject *parent = nullptr);
    ~KapsuleDbusClient() override;

    void refresh();

    /// True when the daemon owns org.kde.kapsule on the system bus.
    [[nodiscard]] bool isServiceAvailable() const;
    [[nodiscard]] bool inventoryReady() const;
    [[nodiscard]] quint64 inventoryRevision() const;
    [[nodiscard]] quint64 serviceGeneration() const;

    /// Daemon version from the Manager property, empty when unavailable.
    [[nodiscard]] QString version() const;

    /// Containers reported by the daemon, in daemon order. Empty on any error.
    [[nodiscard]] QList<ContainerEntry> listContainers() const;

    /// Raw JSON schema describing CreateContainer options.
    [[nodiscard]] QString createSchema() const;
    [[nodiscard]] QString schemaError() const;
    [[nodiscard]] bool supportsImageMethod(const QString &method) const;
    [[nodiscard]] QString imagesJson() const;
    [[nodiscard]] QString imagesError() const;
    [[nodiscard]] bool imagesLoading() const;
    void refreshImageList();
    void importImage(const QString &path, const QString &alias);
    void deleteImage(const QString &fingerprint);
    void refreshImage(const QString &image);
    void refreshAllImages();
    [[nodiscard]] QVariantMap configValues() const;
    [[nodiscard]] QString configError() const;
    [[nodiscard]] bool configLoading() const;
    void refreshConfig();

    void createContainer(const QString &name, const QString &image, const QVariantMap &options);
    void startContainer(const QString &name);
    void stopContainer(const QString &name, bool force = false);
    void deleteContainer(const QString &name, bool force = false);

Q_SIGNALS:
    /// Emitted once per operation. @p success false carries @p error.
    void operationFinished(const QString &containerName, const QString &action, bool success, const QString &error);
    void operationIndeterminate(const QString &containerName, const QString &action, const QString &reason);

    /// Emitted while the daemon is working, and when it renames containers.
    void operationMessage(const QString &containerName, const QString &message);
    void dataChanged();

private Q_SLOTS:
    void onOperationCompleted(const QDBusMessage &signal);
    void onOperationMessage(const QDBusMessage &signal);
    void onContainersChanged();

private:
    struct PendingOperation {
        QString containerName;
        QString action;
        quint64 token;
        bool reportedIndeterminate = false;
    };

    void refreshImageCapabilities();
    void callImageOperation(const QString &method, const QVariantList &arguments, const QString &target, const QString &action);
    void callOperation(const QString &method, const QVariantList &arguments, const QString &containerName, const QString &action);
    void subscribeOperation(const QString &path, const QString &containerName, const QString &action);
    void releaseOperation(const QString &path);
    void failPending(const QString &error);

    QDBusConnection m_bus;
    QHash<QString, PendingOperation> m_pending;
    QHash<QString, QDBusMessage> m_earlyCompletions;
    QList<ContainerEntry> m_containers;
    QString m_version;
    QString m_schema;
    QString m_schemaError;
    QString m_imagesJson;
    QString m_imagesError;
    QSet<QString> m_imageMethods;
    QVariantMap m_configValues;
    QString m_configError;
    bool m_configLoading = false;
    quint64 m_configQueryGeneration = 0;
    bool m_imagesLoading = false;
    quint64 m_imageQueryGeneration = 0;
    bool m_available = false;
    bool m_inventoryLoading = false;
    quint64 m_inventoryRevision = 0;
    bool m_listening = false;
    int m_callsInFlight = 0;
    quint64 m_generation = 0;
    quint64 m_refreshGeneration = 0;
    quint64 m_operationToken = 0;
};