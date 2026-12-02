/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "kapsuledbusclient.h"

#include "containers/containerstates.h"

#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QTimer>
#include <QXmlStreamReader>

using namespace Qt::Literals::StringLiterals;

namespace
{
constexpr int QueryTimeoutMs = 15000;
constexpr int OperationTimeoutMs = 10000;
constexpr int CompletionTimeoutMs = 300000;
constexpr int MaxEarlyCompletions = 256;

QDateTime parseCreated(const QString &raw)
{
    if (raw.isEmpty()) {
        return {};
    }
    QDateTime parsed = QDateTime::fromString(raw, Qt::ISODateWithMs);
    if (!parsed.isValid()) {
        parsed = QDateTime::fromString(raw, Qt::ISODate);
    }
    return parsed;
}

bool isSuccessReply(const QDBusMessage &reply)
{
    return reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty();
}

QString errorText(const QDBusMessage &reply)
{
    if (reply.type() == QDBusMessage::ReplyMessage) {
        return {};
    }
    return reply.errorMessage().isEmpty() ? reply.errorName() : reply.errorMessage();
}
}

KapsuleDbusClient::KapsuleDbusClient(QObject *parent)
    : QObject(parent)
    , m_bus(QDBusConnection::systemBus())
{
    m_listening = m_bus.connect(QLatin1String(Service),
                                QString(),
                                QLatin1String(OperationInterface),
                                QStringLiteral("Completed"),
                                this,
                                SLOT(onOperationCompleted(QDBusMessage)));
    m_bus
        .connect(QLatin1String(Service), QString(), QLatin1String(OperationInterface), QStringLiteral("Message"), this, SLOT(onOperationMessage(QDBusMessage)));
    m_bus.connect(QLatin1String(Service),
                  QLatin1String(ManagerPath),
                  QLatin1String(ManagerInterface),
                  QStringLiteral("ContainersChanged"),
                  this,
                  SLOT(onContainersChanged()));
    auto *watcher = new QDBusServiceWatcher(QLatin1String(Service), m_bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &) {
        ++m_generation;
        m_available = false;
        m_containers.clear();
        m_schema.clear();
        m_schemaError.clear();
        m_version.clear();
        m_imageMethods.clear();
        m_imagesJson.clear();
        m_imagesError.clear();
        m_imagesLoading = false;
        ++m_imageQueryGeneration;
        m_configValues.clear();
        m_configError.clear();
        m_configLoading = false;
        ++m_configQueryGeneration;
        failPending(QStringLiteral("Kapsule service changed during the operation"));
        Q_EMIT dataChanged();
        refresh();
        refreshImageCapabilities();
    });
    refresh();
    refreshImageCapabilities();
}

KapsuleDbusClient::~KapsuleDbusClient() = default;

bool KapsuleDbusClient::isServiceAvailable() const
{
    return m_available;
}

bool KapsuleDbusClient::inventoryReady() const
{
    return m_available && !m_inventoryLoading;
}

quint64 KapsuleDbusClient::inventoryRevision() const
{
    return m_inventoryRevision;
}

quint64 KapsuleDbusClient::serviceGeneration() const
{
    return m_generation;
}

QString KapsuleDbusClient::version() const
{
    return m_version;
}

QList<ContainerEntry> KapsuleDbusClient::listContainers() const
{
    return m_containers;
}

static QList<ContainerEntry> parseContainers(const QDBusMessage &reply)
{
    QList<ContainerEntry> entries;
    if (!isSuccessReply(reply)) {
        return entries;
    }
    const QVariant argument = reply.arguments().constFirst();
    if (!argument.canConvert<QDBusArgument>()) {
        return entries;
    }

    const QDBusArgument list = qvariant_cast<QDBusArgument>(argument);
    if (list.currentType() != QDBusArgument::ArrayType) {
        return entries;
    }

    list.beginArray();
    while (!list.atEnd()) {
        QString name;
        QString status;
        QString image;
        QString created;
        QString mode;
        list.beginStructure();
        list >> name >> status >> image >> created >> mode;
        list.endStructure();

        ContainerEntry entry;
        entry.name = name;
        entry.image = image;
        entry.backend = QString::fromLatin1(ContainerBackendIds::Kapsule);
        entry.state = ContainerStateMapping::fromKapsuleStatus(status);
        entry.status = status;
        entry.mode = mode;
        entry.created = parseCreated(created);
        entries.append(entry);
    }
    list.endArray();

    return entries;
}

QString KapsuleDbusClient::createSchema() const
{
    return m_schema;
}

QString KapsuleDbusClient::schemaError() const
{
    return m_schemaError;
}

bool KapsuleDbusClient::supportsImageMethod(const QString &method) const
{
    return m_imageMethods.contains(method);
}

QString KapsuleDbusClient::imagesJson() const
{
    return m_imagesJson;
}

QString KapsuleDbusClient::imagesError() const
{
    return m_imagesError;
}

bool KapsuleDbusClient::imagesLoading() const
{
    return m_imagesLoading;
}

QVariantMap KapsuleDbusClient::configValues() const
{
    return m_configValues;
}

QString KapsuleDbusClient::configError() const
{
    return m_configError;
}

bool KapsuleDbusClient::configLoading() const
{
    return m_configLoading;
}

void KapsuleDbusClient::refreshConfig()
{
    const quint64 generation = ++m_configQueryGeneration;
    m_configLoading = true;
    m_configError.clear();
    Q_EMIT dataChanged();
    const auto message =
        QDBusMessage::createMethodCall(QLatin1String(Service), QLatin1String(ManagerPath), QLatin1String(ManagerInterface), QStringLiteral("GetConfig"));
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, QueryTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, generation]() {
        const QDBusMessage reply = watcher->reply();
        watcher->deleteLater();
        if (generation != m_configQueryGeneration)
            return;
        m_configLoading = false;
        m_configValues.clear();
        if (isSuccessReply(reply) && reply.arguments().constFirst().canConvert<QDBusArgument>()) {
            const QDBusArgument argument = qvariant_cast<QDBusArgument>(reply.arguments().constFirst());
            if (argument.currentSignature() == QLatin1String("a{ss}")) {
                argument.beginMap();
                while (!argument.atEnd()) {
                    QString key, value;
                    argument.beginMapEntry();
                    argument >> key >> value;
                    argument.endMapEntry();
                    m_configValues.insert(key, value);
                }
                argument.endMap();
            } else {
                m_configError = QStringLiteral("Invalid Kapsule configuration response");
            }
        } else {
            m_configError = errorText(reply);
            if (m_configError.isEmpty())
                m_configError = QStringLiteral("Invalid Kapsule configuration response");
        }
        Q_EMIT dataChanged();
    });
}

void KapsuleDbusClient::refreshImageCapabilities()
{
    const quint64 generation = m_generation;
    auto message = QDBusMessage::createMethodCall(QLatin1String(Service),
                                                  QLatin1String(ManagerPath),
                                                  QStringLiteral("org.freedesktop.DBus.Introspectable"),
                                                  QStringLiteral("Introspect"));
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, QueryTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, generation]() {
        const QDBusMessage reply = watcher->reply();
        watcher->deleteLater();
        if (generation != m_generation) {
            return;
        }
        QSet<QString> methods;
        if (isSuccessReply(reply)) {
            QXmlStreamReader xml(reply.arguments().constFirst().toString());
            const QHash<QString, QPair<QString, QString>> signatures = {
                {QStringLiteral("ListImages"), {QString(), QStringLiteral("s")}},
                {QStringLiteral("ImportImage"), {QStringLiteral("ss"), QStringLiteral("o")}},
                {QStringLiteral("DeleteImage"), {QStringLiteral("s"), QStringLiteral("o")}},
                {QStringLiteral("RefreshImages"), {QStringLiteral("s"), QStringLiteral("o")}},
            };
            bool inManager = false;
            QString method, inputs, outputs;
            while (!xml.atEnd()) {
                xml.readNext();
                if (xml.isStartElement() && xml.name() == QLatin1String("interface")) {
                    inManager = xml.attributes().value(QLatin1String("name")) == QLatin1String(ManagerInterface);
                } else if (xml.isEndElement() && xml.name() == QLatin1String("interface")) {
                    inManager = false;
                } else if (inManager && xml.isStartElement() && xml.name() == QLatin1String("method")) {
                    method = xml.attributes().value(QLatin1String("name")).toString();
                    inputs.clear();
                    outputs.clear();
                } else if (inManager && !method.isEmpty() && xml.isStartElement() && xml.name() == QLatin1String("arg")) {
                    const auto attributes = xml.attributes();
                    const QString type = attributes.value(QLatin1String("type")).toString();
                    if (attributes.value(QLatin1String("direction")) == QLatin1String("out"))
                        outputs += type;
                    else
                        inputs += type;
                } else if (inManager && xml.isEndElement() && xml.name() == QLatin1String("method")) {
                    if (signatures.contains(method) && signatures.value(method) == qMakePair(inputs, outputs))
                        methods.insert(method);
                    method.clear();
                }
            }
            if (xml.hasError()) {
                methods.clear();
            }
        }
        m_imageMethods = methods;
        Q_EMIT dataChanged();
    });
}

void KapsuleDbusClient::refreshImageList()
{
    const quint64 generation = ++m_imageQueryGeneration;
    if (!supportsImageMethod(QStringLiteral("ListImages"))) {
        m_imagesLoading = false;
        m_imagesError = QStringLiteral("Image listing is not supported by this Kapsule service");
        Q_EMIT dataChanged();
        return;
    }
    m_imagesLoading = true;
    m_imagesError.clear();
    Q_EMIT dataChanged();
    const auto message =
        QDBusMessage::createMethodCall(QLatin1String(Service), QLatin1String(ManagerPath), QLatin1String(ManagerInterface), QStringLiteral("ListImages"));
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, QueryTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, generation]() {
        const QDBusMessage reply = watcher->reply();
        watcher->deleteLater();
        if (generation != m_imageQueryGeneration) {
            return;
        }
        m_imagesLoading = false;
        m_imagesJson = isSuccessReply(reply) ? reply.arguments().constFirst().toString() : QString();
        m_imagesError = m_imagesJson.isEmpty() ? errorText(reply) : QString();
        if (m_imagesJson.isEmpty() && m_imagesError.isEmpty()) {
            m_imagesError = QStringLiteral("Invalid image list response");
        }
        Q_EMIT dataChanged();
    });
}

void KapsuleDbusClient::callImageOperation(const QString &method, const QVariantList &arguments, const QString &target, const QString &action)
{
    if (!supportsImageMethod(method)) {
        Q_EMIT operationFinished(target, action, false, QStringLiteral("This image operation is not supported by the Kapsule service"));
        return;
    }
    callOperation(method, arguments, target, action);
}

void KapsuleDbusClient::importImage(const QString &path, const QString &alias)
{
    if (path.trimmed().isEmpty()) {
        Q_EMIT operationFinished(path, QStringLiteral("image-import"), false, QStringLiteral("Image directory is required"));
        return;
    }
    callImageOperation(QStringLiteral("ImportImage"), {path, alias}, alias.isEmpty() ? path : alias, QStringLiteral("image-import"));
}

void KapsuleDbusClient::deleteImage(const QString &fingerprint)
{
    if (fingerprint.trimmed().isEmpty()) {
        Q_EMIT operationFinished(fingerprint, QStringLiteral("image-delete"), false, QStringLiteral("Image fingerprint is required"));
        return;
    }
    callImageOperation(QStringLiteral("DeleteImage"), {fingerprint}, fingerprint, QStringLiteral("image-delete"));
}

void KapsuleDbusClient::refreshImage(const QString &image)
{
    if (image.trimmed().isEmpty()) {
        Q_EMIT operationFinished(image, QStringLiteral("image-refresh"), false, QStringLiteral("An explicit image is required"));
        return;
    }
    callImageOperation(QStringLiteral("RefreshImages"), {image}, image, QStringLiteral("image-refresh"));
}

void KapsuleDbusClient::refreshAllImages()
{
    callImageOperation(QStringLiteral("RefreshImages"), {QString()}, QStringLiteral("all"), QStringLiteral("image-refresh-all"));
}

void KapsuleDbusClient::onContainersChanged()
{
    refresh();
}

void KapsuleDbusClient::refresh()
{
    ++m_inventoryRevision;
    m_inventoryLoading = true;
    Q_EMIT dataChanged();
    const quint64 generation = ++m_refreshGeneration;
    if (!m_schemaError.isEmpty()) {
        m_schemaError.clear();
        Q_EMIT dataChanged();
    }
    auto query = [this, generation](QDBusMessage message, auto handler) {
        auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, QueryTimeoutMs), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, generation, handler]() {
            const QDBusMessage reply = watcher->reply();
            watcher->deleteLater();
            if (generation != m_refreshGeneration) {
                return;
            }
            handler(reply);
            Q_EMIT dataChanged();
        });
    };
    auto list =
        QDBusMessage::createMethodCall(QLatin1String(Service), QLatin1String(ManagerPath), QLatin1String(ManagerInterface), QStringLiteral("ListContainers"));
    query(list, [this](const QDBusMessage &reply) {
        m_available = isSuccessReply(reply);
        m_containers = parseContainers(reply);
        m_inventoryLoading = false;
    });
    auto schema =
        QDBusMessage::createMethodCall(QLatin1String(Service), QLatin1String(ManagerPath), QLatin1String(ManagerInterface), QStringLiteral("GetCreateSchema"));
    query(schema, [this](const QDBusMessage &reply) {
        m_schema = isSuccessReply(reply) ? reply.arguments().constFirst().toString() : QString();
        m_schemaError = m_schema.isEmpty() ? errorText(reply) : QString();
        if (m_schema.isEmpty() && m_schemaError.isEmpty()) {
            m_schemaError = QStringLiteral("Invalid create schema response");
        }
    });
    auto version = QDBusMessage::createMethodCall(QLatin1String(Service),
                                                  QLatin1String(ManagerPath),
                                                  QStringLiteral("org.freedesktop.DBus.Properties"),
                                                  QStringLiteral("Get"));
    version << QString::fromLatin1(ManagerInterface) << QStringLiteral("Version");
    query(version, [this](const QDBusMessage &reply) {
        m_version = isSuccessReply(reply) ? qvariant_cast<QDBusVariant>(reply.arguments().constFirst()).variant().toString() : QString();
    });
}

void KapsuleDbusClient::createContainer(const QString &name, const QString &image, const QVariantMap &options)
{
    QVariantMap typedOptions = options;
    for (auto &value : typedOptions) {
        if (value.metaType() == QMetaType::fromType<QVariantList>()) {
            value = value.toStringList();
        }
    }
    callOperation(QStringLiteral("CreateContainer"), {name, image, typedOptions}, name, QLatin1String(CreateAction));
}

void KapsuleDbusClient::startContainer(const QString &name)
{
    callOperation(QStringLiteral("StartContainer"), {name}, name, QLatin1String(StartAction));
}

void KapsuleDbusClient::stopContainer(const QString &name, bool force)
{
    callOperation(QStringLiteral("StopContainer"), {name, force}, name, QLatin1String(StopAction));
}

void KapsuleDbusClient::deleteContainer(const QString &name, bool force)
{
    callOperation(QStringLiteral("DeleteContainer"), {name, force}, name, QLatin1String(RemoveAction));
}

void KapsuleDbusClient::callOperation(const QString &method, const QVariantList &arguments, const QString &containerName, const QString &action)
{
    const QDBusMessage message = QDBusMessage::createMethodCall(QLatin1String(Service), QLatin1String(ManagerPath), QLatin1String(ManagerInterface), method);
    QDBusMessage call = message;
    for (const QVariant &argument : arguments) {
        call << argument;
    }
    if (!m_listening) {
        Q_EMIT operationFinished(containerName, action, false, QStringLiteral("Cannot subscribe to operation completion"));
        return;
    }
    ++m_callsInFlight;
    const quint64 generation = m_generation;
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call, OperationTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, generation, containerName, action]() {
        const QDBusMessage reply = watcher->reply();
        watcher->deleteLater();
        --m_callsInFlight;
        if (generation != m_generation) {
            Q_EMIT operationIndeterminate(containerName, action, QStringLiteral("The Kapsule service changed before the operation could be confirmed."));
        } else if (reply.type() == QDBusMessage::ErrorMessage) {
            const auto type = QDBusError(reply).type();
            const QString error = errorText(reply);
            if (type == QDBusError::NoReply || type == QDBusError::Timeout || type == QDBusError::TimedOut || type == QDBusError::Disconnected) {
                Q_EMIT operationIndeterminate(containerName, action, error);
            } else {
                Q_EMIT operationFinished(containerName, action, false, error);
            }
        } else if (!isSuccessReply(reply) || !reply.arguments().constFirst().canConvert<QDBusObjectPath>()) {
            Q_EMIT operationIndeterminate(containerName, action, QStringLiteral("Invalid operation response"));
        } else {
            const QString path = qvariant_cast<QDBusObjectPath>(reply.arguments().constFirst()).path();
            if (path.isEmpty() || path == u"/"_s || m_pending.contains(path)) {
                Q_EMIT operationIndeterminate(containerName, action, QStringLiteral("Invalid or duplicate operation path"));
            } else {
                subscribeOperation(path, containerName, action);
            }
        }
        if (m_callsInFlight == 0) {
            m_earlyCompletions.clear();
        }
    });
}

void KapsuleDbusClient::subscribeOperation(const QString &path, const QString &containerName, const QString &action)
{
    PendingOperation operation;
    operation.containerName = containerName;
    operation.action = action;
    operation.token = ++m_operationToken;
    m_pending.insert(path, operation);

    const auto early = m_earlyCompletions.find(path);
    if (early != m_earlyCompletions.end()) {
        const QDBusMessage signal = early.value();
        m_earlyCompletions.erase(early);
        onOperationCompleted(signal);
        return;
    }
    QTimer::singleShot(CompletionTimeoutMs, this, [this, path, containerName, action, token = operation.token]() {
        auto it = m_pending.find(path);
        if (it == m_pending.end() || it->token != token || it->reportedIndeterminate) {
            return;
        }
        it->reportedIndeterminate = true;
        Q_EMIT operationIndeterminate(containerName, action, QStringLiteral("Timed out waiting for operation completion"));
    });
}

void KapsuleDbusClient::releaseOperation(const QString &path)
{
    m_pending.remove(path);
}

void KapsuleDbusClient::failPending(const QString &error)
{
    const auto pending = m_pending;
    m_pending.clear();
    m_earlyCompletions.clear();
    for (const auto &operation : pending) {
        if (!operation.reportedIndeterminate)
            Q_EMIT operationIndeterminate(operation.containerName, operation.action, error);
    }
}

void KapsuleDbusClient::onOperationCompleted(const QDBusMessage &signal)
{
    const QString path = signal.path();
    if (!m_pending.contains(path)) {
        if (m_callsInFlight > 0 && m_earlyCompletions.size() < MaxEarlyCompletions) {
            m_earlyCompletions.insert(path, signal);
        }
        return;
    }
    auto pending = m_pending.find(path);
    const PendingOperation operation = *pending;
    const auto arguments = signal.arguments();
    if (arguments.size() != 2 || arguments.at(0).metaType() != QMetaType::fromType<bool>() || arguments.at(1).metaType() != QMetaType::fromType<QString>()) {
        if (!pending->reportedIndeterminate) {
            pending->reportedIndeterminate = true;
            Q_EMIT operationIndeterminate(operation.containerName, operation.action, QStringLiteral("Invalid operation completion signal"));
        }
        return;
    }
    releaseOperation(path);
    Q_EMIT operationFinished(operation.containerName, operation.action, arguments.at(0).toBool(), arguments.at(1).toString());
}

void KapsuleDbusClient::onOperationMessage(const QDBusMessage &signal)
{
    const auto pending = m_pending.constFind(signal.path());
    if (pending == m_pending.cend()) {
        return;
    }
    Q_EMIT operationMessage(pending->containerName, signal.arguments().value(1).toString());
}
