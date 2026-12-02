/*
 *   SPDX-License-Identifier: GPL-3.0-or-later
 *   SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
 */

#include "containers/containeractions.h"
#include "containers/containerbackend.h"
#include "containers/containerentry.h"
#include "containers/containerhub.h"
#include "containers/containerstates.h"

#include <QSignalSpy>
#include <QTest>

namespace
{
/// Backend stub with scripted availability and containers.
class FakeBackend : public ContainerBackend
{
public:
    FakeBackend(QString ID, bool Available, QList<ContainerEntry> Entries)
        : backendId(std::move(ID))
        , available(Available)
        , entries(std::move(Entries))
    {
    }

    QString id() const override
    {
        return backendId;
    }
    bool isAvailable() const override
    {
        return available;
    }
    QString version() const override
    {
        return QStringLiteral("1.0");
    }
    QList<ContainerEntry> containers() const override
    {
        return entries;
    }
    QStringList supportedActions() const override
    {
        return actions;
    }

    QString backendId;
    bool available;
    QList<ContainerEntry> entries;
    QStringList actions = {QString::fromLatin1(ContainerActions::Terminal)};
};

ContainerEntry makeEntry(const QString &backend, const QString &name, const QString &state)
{
    ContainerEntry entry;
    entry.backend = backend;
    entry.name = name;
    entry.image = QStringLiteral("image-") + name;
    entry.state = state;
    entry.status = state;
    return entry;
}
}

class ContainerHubTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void entryKeyCombinesBackendAndName();
    void entryToVariantMapExposesStableFields();
    void hubReportsNoAvailableBackend();
    void hubListsContainersFromAvailableBackendsOnly();
    void hubKeepsSameNameFromBothBackends();
    void hubExposesCapabilitiesPerBackend();
    void hubSupportsRejectsUnavailableBackend();
    void distroboxStatusMapsToStates_data();
    void distroboxStatusMapsToStates();
    void kapsuleStatusMapsToStates_data();
    void kapsuleStatusMapsToStates();
};

void ContainerHubTest::entryKeyCombinesBackendAndName()
{
    const ContainerEntry entry = makeEntry(QString::fromLatin1(ContainerBackendIds::Kapsule), QStringLiteral("dev"), QStringLiteral("running"));

    QCOMPARE(entry.key(), QStringLiteral("kapsule:dev"));
}

void ContainerHubTest::entryToVariantMapExposesStableFields()
{
    const ContainerEntry entry = makeEntry(QString::fromLatin1(ContainerBackendIds::Distrobox), QStringLiteral("dev"), QStringLiteral("stopped"));

    const QVariantMap map = entry.toVariantMap();

    QCOMPARE(map.value(QStringLiteral("name")).toString(), QStringLiteral("dev"));
    QCOMPARE(map.value(QStringLiteral("backend")).toString(), QStringLiteral("distrobox"));
    QCOMPARE(map.value(QStringLiteral("state")).toString(), QStringLiteral("stopped"));
    QCOMPARE(map.value(QStringLiteral("key")).toString(), QStringLiteral("distrobox:dev"));
}

void ContainerHubTest::hubReportsNoAvailableBackend()
{
    FakeBackend distrobox(QString::fromLatin1(ContainerBackendIds::Distrobox),
                          false,
                          {makeEntry(QString::fromLatin1(ContainerBackendIds::Distrobox), QStringLiteral("dev"), QStringLiteral("running"))});
    ContainerHub hub;
    hub.registerBackend(&distrobox);

    QVERIFY(!hub.hasAvailableBackend());
    QVERIFY(hub.availableBackends().isEmpty());
    QVERIFY(hub.containers().isEmpty());
}

void ContainerHubTest::hubListsContainersFromAvailableBackendsOnly()
{
    FakeBackend distrobox(QString::fromLatin1(ContainerBackendIds::Distrobox),
                          false,
                          {makeEntry(QString::fromLatin1(ContainerBackendIds::Distrobox), QStringLiteral("old"), QStringLiteral("running"))});
    FakeBackend kapsule(QString::fromLatin1(ContainerBackendIds::Kapsule),
                        true,
                        {makeEntry(QString::fromLatin1(ContainerBackendIds::Kapsule), QStringLiteral("dev"), QStringLiteral("running"))});
    ContainerHub hub;
    hub.registerBackend(&distrobox);
    hub.registerBackend(&kapsule);

    const QVariantList containers = hub.containers();

    QCOMPARE(containers.size(), 1);
    QCOMPARE(containers.constFirst().toMap().value(QStringLiteral("key")).toString(), QStringLiteral("kapsule:dev"));
    QCOMPARE(hub.containersForBackend(QStringLiteral("kapsule")).size(), 1);
    QVERIFY(hub.containersForBackend(QStringLiteral("distrobox")).isEmpty());
    QVERIFY(hub.capabilitiesForBackend(QStringLiteral("kapsule")).contains(QStringLiteral("kapsule")));
    QVERIFY(hub.capabilitiesForBackend(QStringLiteral("distrobox")).isEmpty());
    QCOMPARE(hub.availableBackends(), QStringList{QStringLiteral("kapsule")});
}

void ContainerHubTest::hubKeepsSameNameFromBothBackends()
{
    FakeBackend distrobox(QString::fromLatin1(ContainerBackendIds::Distrobox),
                          true,
                          {makeEntry(QString::fromLatin1(ContainerBackendIds::Distrobox), QStringLiteral("dev"), QStringLiteral("running"))});
    FakeBackend kapsule(QString::fromLatin1(ContainerBackendIds::Kapsule),
                        true,
                        {makeEntry(QString::fromLatin1(ContainerBackendIds::Kapsule), QStringLiteral("dev"), QStringLiteral("stopped"))});
    ContainerHub hub;
    hub.registerBackend(&distrobox);
    hub.registerBackend(&kapsule);

    const QVariantList containers = hub.containers();

    // Backend iteration order is not part of the contract; only uniqueness is.
    QCOMPARE(containers.size(), 2);
    QStringList keys;
    keys.reserve(containers.size());
    for (const QVariant &value : containers) {
        keys.append(value.toMap().value(QStringLiteral("key")).toString());
    }
    keys.sort();
    QCOMPARE(keys, (QStringList{QStringLiteral("distrobox:dev"), QStringLiteral("kapsule:dev")}));
}

void ContainerHubTest::hubExposesCapabilitiesPerBackend()
{
    FakeBackend distrobox(QString::fromLatin1(ContainerBackendIds::Distrobox), true, {});
    distrobox.actions = {QString::fromLatin1(ContainerActions::Clone), QString::fromLatin1(ContainerActions::Terminal)};
    FakeBackend kapsule(QString::fromLatin1(ContainerBackendIds::Kapsule), true, {});
    ContainerHub hub;
    hub.registerBackend(&distrobox);
    hub.registerBackend(&kapsule);

    const QVariantMap capabilities = hub.backendCapabilities();

    QCOMPARE(capabilities.value(QStringLiteral("distrobox")).toStringList(), distrobox.actions);
    QCOMPARE(capabilities.value(QStringLiteral("kapsule")).toStringList(), kapsule.actions);

    const QVariantList info = hub.backendInfo();
    QCOMPARE(info.size(), 2);
}

void ContainerHubTest::hubSupportsRejectsUnavailableBackend()
{
    FakeBackend kapsule(QString::fromLatin1(ContainerBackendIds::Kapsule), false, {});
    kapsule.actions = {QString::fromLatin1(ContainerActions::Terminal)};
    ContainerHub hub;
    hub.registerBackend(&kapsule);

    QVERIFY(!hub.supports(QStringLiteral("kapsule"), QString::fromLatin1(ContainerActions::Terminal)));
    QVERIFY(!hub.supports(QStringLiteral("unknown"), QString::fromLatin1(ContainerActions::Terminal)));
}

void ContainerHubTest::distroboxStatusMapsToStates_data()
{
    QTest::addColumn<QString>("status");
    QTest::addColumn<QString>("expected");

    QTest::newRow("up") << QStringLiteral("Up 2 hours") << QString::fromLatin1(ContainerStates::Running);
    QTest::newRow("running") << QStringLiteral("Running") << QString::fromLatin1(ContainerStates::Running);
    QTest::newRow("exited") << QStringLiteral("Exited (0) 3 days ago") << QString::fromLatin1(ContainerStates::Stopped);
    QTest::newRow("created") << QStringLiteral("Created") << QString::fromLatin1(ContainerStates::Stopped);
    QTest::newRow("empty") << QString() << QString::fromLatin1(ContainerStates::Unknown);
}

void ContainerHubTest::distroboxStatusMapsToStates()
{
    QFETCH(QString, status);
    QFETCH(QString, expected);

    QCOMPARE(ContainerStateMapping::fromDistroboxStatus(status), expected);
}

void ContainerHubTest::kapsuleStatusMapsToStates_data()
{
    QTest::addColumn<QString>("status");
    QTest::addColumn<QString>("expected");

    QTest::newRow("running") << QStringLiteral("Running") << QString::fromLatin1(ContainerStates::Running);
    QTest::newRow("stopped") << QStringLiteral("Stopped") << QString::fromLatin1(ContainerStates::Stopped);
    QTest::newRow("starting") << QStringLiteral("Starting") << QString::fromLatin1(ContainerStates::Starting);
    QTest::newRow("stopping") << QStringLiteral("Stopping") << QString::fromLatin1(ContainerStates::Stopping);
    QTest::newRow("error") << QStringLiteral("Error") << QString::fromLatin1(ContainerStates::Unknown);
}

void ContainerHubTest::kapsuleStatusMapsToStates()
{
    QFETCH(QString, status);
    QFETCH(QString, expected);

    QCOMPARE(ContainerStateMapping::fromKapsuleStatus(status), expected);
}

QTEST_GUILESS_MAIN(ContainerHubTest)
#include "containertest.moc"