/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "distroboxcli.h"

#include <QEventLoop>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>

using namespace Qt::Literals::StringLiterals;

namespace
{
bool isFlatpakRuntime()
{
    return QFile::exists(u"/.flatpak-info"_s);
}
}

namespace DistroboxCli
{
QString runCommand(const QString &command, bool &success)
{
    QString actualCommand = u"/usr/bin/env "_s + command;

    if (isFlatpakRuntime()) {
        actualCommand = u"flatpak-spawn --host /usr/bin/env "_s + command;
    }

    QString output;
    QProcess process;
    QObject::connect(&process, &QProcess::finished, [&process, &output, &success](int exitCode, QProcess::ExitStatus) {
        output = QString::fromUtf8(process.readAllStandardOutput());
        success = (exitCode == 0);
    });

    QEventLoop loop;
    QObject::connect(&process, &QProcess::finished, &loop, &QEventLoop::quit);

    process.start(u"sh"_s, QStringList() << QLatin1String("-c") << actualCommand);
    loop.exec();

    return output;
}

AvailableImages availableImages()
{
    bool success = false;
    const QString output = runCommand(u"distrobox create -C"_s, success);
    if (!success) {
        return {};
    }

    QStringList lines = output.split(QChar::fromLatin1('\n'), Qt::SkipEmptyParts);
    if (!lines.isEmpty() && lines.first().trimmed().isEmpty()) {
        lines.removeFirst();
    }

    AvailableImages images;
    images.displayNames = lines;
    images.fullNames = lines;
    return images;
}

QString containersJson()
{
    bool success = false;
    const QString output = runCommand(u"distrobox list --no-color"_s, success);
    if (!success) {
        return u"[]"_s;
    }

    QJsonArray containerArray;
    bool foundHeader = false;
    for (const QString &line : output.split(QLatin1Char('\n'))) {
        const auto fields = line.split(QLatin1Char('|'));
        if (fields.size() != 4) {
            continue;
        }
        if (!foundHeader) {
            foundHeader = fields[0].trimmed() == u"ID" && fields[1].trimmed() == u"NAME";
            continue;
        }
        QJsonObject container;
        container[u"engineId"_s] = fields[0].trimmed();
        container[u"name"_s] = fields[1].trimmed();
        container[u"status"_s] = fields[2].trimmed();
        container[u"image"_s] = fields[3].trimmed();
        containerArray.append(container);
    }

    return QString::fromUtf8(QJsonDocument(containerArray).toJson());
}

QString availableImagesJson(const AvailableImages &images)
{
    if (images.displayNames.isEmpty() || images.fullNames.isEmpty()) {
        return u"[]"_s;
    }

    QJsonArray imageArray;
    for (int i = 0; i < images.displayNames.size() && i < images.fullNames.size(); ++i) {
        QJsonObject image;
        image[u"display"_s] = images.displayNames[i];
        image[u"full"_s] = images.fullNames[i];
        imageArray.append(image);
    }

    return QString::fromUtf8(QJsonDocument(imageArray).toJson());
}

QString distroboxVersion()
{
    bool success = false;
    const QString output = runCommand(u"distrobox --version"_s, success);
    if (!success || output.trimmed().isEmpty()) {
        return {};
    }

    // Output is like "distrobox version 2.0.0-rc.4" or "distrobox: 1.7.2.1"
    const QString firstLine = output.trimmed().split(QLatin1Char('\n')).first();
    return firstLine.section(QLatin1Char(' '), -1).trimmed();
}

QString distroboxPath()
{
    bool success = false;
    const QString output = runCommand(u"sh -c 'command -v distrobox'"_s, success);
    if (!success) {
        return {};
    }

    return output.trimmed();
}

bool isFlatpak()
{
    return isFlatpakRuntime();
}
}
