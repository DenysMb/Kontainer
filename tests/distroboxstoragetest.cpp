/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "distroboxstorage.h"

#include <KFormat>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::Literals::StringLiterals;

class DistroboxStorageTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase();
    void cleanupTestCase();
    void sizesFromBothEngines();
    void customHomes();

private:
    bool writeFile(const QString &name, const QByteArray &contents);
    QTemporaryDir m_directory;
    QByteArray m_originalPath;
};

bool DistroboxStorageTest::writeFile(const QString &name, const QByteArray &contents)
{
    QFile file(m_directory.filePath(name));
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size()
        && file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
}

void DistroboxStorageTest::initTestCase()
{
    QVERIFY(m_directory.isValid());
    m_originalPath = qgetenv("PATH");
    const QByteArray path = QFile::encodeName(m_directory.path()) + ':' + m_originalPath;
    qputenv("PATH", path);
    QVERIFY(writeFile(u"podman"_s, R"(#!/bin/sh
case "$1" in
    info) printf 'false\n' ;;
    container)
        cat "$(dirname "$0")/podman.json"
        # A mixed request can include an ID that belongs to Docker.
        exit 1 ;;
esac
)"));
    QVERIFY(writeFile(u"docker"_s, R"(#!/bin/sh
case "$1" in
    context) printf 'unix:///var/run/docker.sock\n' ;;
    container) cat "$(dirname "$0")/docker.json" ;;
esac
)"));
}

void DistroboxStorageTest::cleanupTestCase()
{
    qputenv("PATH", m_originalPath);
}

void DistroboxStorageTest::sizesFromBothEngines()
{
    QVERIFY(writeFile(u"podman.json"_s, R"([
        {"Id":"111111111111aaaa","Name":"box","SizeRw":0,"SizeRootFs":2048},
        {"Id":"222222222222bbbb","SizeRw":512,"SizeRootFs":-1},
        {"Id":"333333333333cccc","SizeRw":null}
    ])"));
    QVERIFY(writeFile(u"docker.json"_s, R"([
        {"Id":"444444444444dddd","Name":"/box","SizeRw":1024,"SizeRootFs":4096},
        {"Id":"555555555555eeee","SizeRw":1024,"SizeRootFs":4096}
    ])"));

    const auto sizes = DistroboxStorage::measure({u"111111111111"_s, u"222222222222"_s, u"333333333333"_s, u"444444444444"_s, u"666666666666"_s}, false);
    QCOMPARE(sizes.size(), 4);
    QCOMPARE(sizes.value(u"111111111111"_s).toMap().value(u"writable"_s).toString(), KFormat().formatByteSize(0));
    QCOMPARE(sizes.value(u"111111111111"_s).toMap().value(u"total"_s).toString(), KFormat().formatByteSize(2048));
    QCOMPARE(sizes.value(u"222222222222"_s).toMap().value(u"writable"_s).toString(), KFormat().formatByteSize(512));
    QVERIFY(sizes.value(u"222222222222"_s).toMap().value(u"total"_s).toString().isEmpty());
    QVERIFY(sizes.value(u"333333333333"_s).toMap().value(u"writable"_s).toString().isEmpty());
    QCOMPARE(sizes.value(u"444444444444"_s).toMap().value(u"writable"_s).toString(), KFormat().formatByteSize(1024));
    QCOMPARE(sizes.value(u"444444444444"_s).toMap().value(u"total"_s).toString(), KFormat().formatByteSize(4096));
}

void DistroboxStorageTest::customHomes()
{
    const QString sharedHome = m_directory.filePath(u"shared"_s);
    const QString customHome = m_directory.filePath(u"shared/custom home"_s);
    const QString sharedAlias = m_directory.filePath(u"shared alias"_s);
    const QString missingHome = m_directory.filePath(u"missing"_s);
    QVERIFY(QDir().mkpath(customHome));
    QVERIFY(QFile::link(sharedHome, sharedAlias));
    QVERIFY(writeFile(u"du"_s, R"(#!/bin/sh
[ "$#" -eq 6 ] && [ "${6##*/}" = "custom home" ] || exit 1
printf '512\t%s\0' "$6"
printf 'measured\n' >> "$(dirname "$0")/du-calls"
)"));

    QJsonArray containers;
    const QStringList homes{sharedHome, customHome, customHome, sharedAlias, missingHome};
    QStringList ids;
    for (qsizetype i = 0; i < homes.size(); ++i) {
        const QString id = QString::number(i).repeated(12);
        ids.append(id);
        const QString home = homes.at(i);
        QJsonArray env{QString(u"HOME="_s + home)};
        if (i != 0) {
            env.append(QString(u"DISTROBOX_HOST_HOME="_s + sharedHome));
        }
        const QJsonObject mount{{u"Type"_s, u"bind"_s}, {u"Source"_s, home}, {u"Destination"_s, home}};
        containers.append(QJsonObject{
            {u"Id"_s, id},
            {u"SizeRw"_s, 1024},
            {u"SizeRootFs"_s, 2048},
            {u"Config"_s, QJsonObject{{u"Env"_s, env}}},
            {u"Mounts"_s, QJsonArray{mount, mount}},
        });
    }
    QVERIFY(writeFile(u"podman.json"_s, QJsonDocument(containers).toJson()));
    const auto sizes = DistroboxStorage::measure(ids, false);
    QCOMPARE(sizes.size(), ids.size());
    QCOMPARE(sizes.value(ids[0]).toMap().value(u"writable"_s).toString(), KFormat().formatByteSize(1024));
    for (const auto &id : {ids[1], ids[2]}) {
        QCOMPARE(sizes.value(id).toMap().value(u"writable"_s).toString(), KFormat().formatByteSize(1536));
        QCOMPARE(sizes.value(id).toMap().value(u"total"_s).toString(), KFormat().formatByteSize(2560));
    }
    QCOMPARE(sizes.value(ids[3]).toMap().value(u"writable"_s).toString(), KFormat().formatByteSize(1024));
    QVERIFY(sizes.value(ids[4]).toMap().value(u"writable"_s).toString().isEmpty());
    QVERIFY(sizes.value(ids[4]).toMap().value(u"total"_s).toString().isEmpty());

    QFile calls(m_directory.filePath(u"du-calls"_s));
    QVERIFY(calls.open(QIODevice::ReadOnly));
    QCOMPARE(calls.readAll(), QByteArray("measured\n"));
}

QTEST_GUILESS_MAIN(DistroboxStorageTest)

#include "distroboxstoragetest.moc"
