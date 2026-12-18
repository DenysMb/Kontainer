/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "distroboxstorage.h"

#include <KFormat>
#include <QDeadlineTimer>
#include <QFile>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>

#include <algorithm>
#include <limits>

using namespace Qt::Literals::StringLiterals;

namespace
{
struct CommandResult {
    QByteArray output;
    QByteArray errors;
    bool success = false;
};

class StorageMeasurement
{
public:
    explicit StorageMeasurement(bool flatpak)
        : m_flatpak(flatpak)
    {
    }

    QVariantMap measure(const QStringList &engineIds);

private:
    CommandResult run(const QString &command, const QStringList &args) const;
    bool hasLocalMounts(const QString &engine) const;
    qint64 customHomeSize(const QJsonObject &container, const QString &engine);

    const bool m_flatpak;
    const QDeadlineTimer m_deadline{30000};
    QHash<QString, bool> m_localMounts;
    QHash<QString, qint64> m_homeSizes;
};

CommandResult StorageMeasurement::run(const QString &command, const QStringList &args) const
{
    const int timeout = qMin<qint64>(m_deadline.remainingTime(), 10000);
    if (timeout <= 0) {
        return {};
    }

    QProcess process;
    if (m_flatpak) {
        process.start(u"flatpak-spawn"_s, QStringList{u"--host"_s, u"--watch-bus"_s, u"/usr/bin/env"_s, command} + args);
    } else {
        process.start(command, args);
    }
    if (!process.waitForFinished(timeout)) {
        if (process.state() != QProcess::NotRunning) {
            process.kill();
            process.waitForFinished();
        }
        return {};
    }
    if (process.exitStatus() != QProcess::NormalExit) {
        return {};
    }
    return {process.readAllStandardOutput(), process.readAllStandardError(), process.exitCode() == 0};
}

bool StorageMeasurement::hasLocalMounts(const QString &engine) const
{
    // The source of a bind mount on a remote engine is not a local path.
    if (engine == u"podman") {
        const auto info = run(engine, {u"info"_s, u"--format"_s, u"{{.Host.ServiceIsRemote}}"_s});
        return info.success && info.output.trimmed() == "false";
    }
    const auto context = run(engine, {u"context"_s, u"inspect"_s, u"--format"_s, u"{{.Endpoints.docker.Host}}"_s});
    return context.success && context.output.trimmed().startsWith("unix://");
}

qint64 StorageMeasurement::customHomeSize(const QJsonObject &container, const QString &engine)
{
    QString home;
    QString sharedHome;
    const auto env = container.value(u"Config"_s).toObject().value(u"Env"_s).toArray();
    for (const auto &value : env) {
        const QString variable = value.toString();
        if (variable.startsWith(u"HOME=")) {
            home = variable.mid(5);
        } else if (variable.startsWith(u"DISTROBOX_HOST_HOME=")) {
            sharedHome = variable.mid(20);
        }
    }
    // Distrobox sets DISTROBOX_HOST_HOME only when it overrides HOME.
    if (sharedHome.isEmpty() || sharedHome == home) {
        return 0;
    }

    QString source;
    const auto mounts = container.value(u"Mounts"_s).toArray();
    for (const auto &value : mounts) {
        const auto mount = value.toObject();
        if (mount.value(u"Destination"_s).toString() == home && mount.value(u"Type"_s).toString() == u"bind") {
            source = mount.value(u"Source"_s).toString();
            break;
        }
    }
    if (!source.startsWith(u'/') || !sharedHome.startsWith(u'/')) {
        return -1;
    }
    if (!m_localMounts.contains(engine)) {
        m_localMounts.insert(engine, hasLocalMounts(engine));
    }
    if (!m_localMounts.value(engine)) {
        return -1;
    }

    const auto paths = run(u"realpath"_s, {u"-ez"_s, u"--"_s, source, sharedHome});
    const auto resolved = paths.output.split('\0');
    if (!paths.success || resolved.size() != 3 || resolved[0].isEmpty() || resolved[1].isEmpty()) {
        return -1;
    }
    if (resolved[0] == resolved[1]) {
        return 0;
    }
    const QByteArray homePrefix = resolved[0] + '/';
    if (resolved[0] == "/" || resolved[1].startsWith(homePrefix)) {
        return -1;
    }

    const QString path = QFile::decodeName(resolved[0]);
    if (!m_homeSizes.contains(path)) {
        // Inspect sizes exclude bind mounts. Add the custom home once to each
        // size, in logical bytes, without following symlinks or other filesystems.
        const auto usage = run(u"du"_s, {u"-sx"_s, u"--apparent-size"_s, u"--block-size=1"_s, u"--null"_s, u"--"_s, path});
        bool ok = false;
        const auto separator = usage.output.indexOf('\t');
        const qint64 size = separator > 0 ? usage.output.first(separator).toLongLong(&ok) : -1;
        m_homeSizes.insert(path, usage.success && ok && size >= 0 ? size : -1);
    }
    return m_homeSizes.value(path);
}

QString formatSize(qint64 size, qint64 homeSize)
{
    if (size < 0 || homeSize < 0 || size > std::numeric_limits<qint64>::max() - homeSize) {
        return {};
    }
    return KFormat().formatByteSize(size + homeSize);
}

QVariantMap StorageMeasurement::measure(const QStringList &engineIds)
{
    static const QRegularExpression idPattern(u"^[a-f0-9]{12,64}$"_s);
    QStringList remainingIds;
    for (const auto &id : engineIds) {
        if (idPattern.match(id).hasMatch()) {
            remainingIds.append(id);
        }
    }
    remainingIds.removeDuplicates();

    QVariantMap results;
    for (const auto &engine : {u"podman"_s, u"docker"_s}) {
        if (remainingIds.isEmpty()) {
            break;
        }
        // Inspect only the listed IDs. Both engines may return valid entries
        // alongside errors for missing IDs (e.g. a container removed mid-refresh).
        const auto inspect = run(engine, QStringList{u"container"_s, u"inspect"_s, u"--size"_s} + remainingIds);
        const auto containers = QJsonDocument::fromJson(inspect.output).array();
        for (const auto &value : containers) {
            const auto container = value.toObject();
            const QString fullId = container.value(u"Id"_s).toString();
            const auto match = std::find_if(remainingIds.cbegin(), remainingIds.cend(), [&fullId](const QString &id) {
                return fullId.startsWith(id);
            });
            if (match == remainingIds.cend()) {
                continue;
            }
            const QString id = *match;
            remainingIds.removeOne(id);
            const qint64 writable = container.value(u"SizeRw"_s).toInteger(-1);
            const qint64 total = container.value(u"SizeRootFs"_s).toInteger(-1);
            // Some Podman versions log a sizing error but still serialize a zero.
            const bool failedSize = engine == u"podman" && inspect.errors.contains(fullId.toLatin1());
            const qint64 home = !failedSize && (writable >= 0 || total >= 0) ? customHomeSize(container, engine) : -1;
            QVariantMap sizes;
            sizes.insert(u"writable"_s, failedSize ? QString() : formatSize(writable, home));
            sizes.insert(u"total"_s, failedSize || total < writable ? QString() : formatSize(total, home));
            results.insert(id, sizes);
        }
    }
    return results;
}
}

QVariantMap DistroboxStorage::measure(const QStringList &engineIds, bool flatpak)
{
    return StorageMeasurement(flatpak).measure(engineIds);
}
