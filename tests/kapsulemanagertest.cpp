/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "kapsule/kapsulemanager.h"
#include "kapsule/kapsuledbusclient.h"
#include "terminallauncher.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QSignalSpy>
#include <QTest>

namespace TerminalLauncher
{
bool launch(const QString &, const QString &, QObject *, const std::function<void(bool)> &)
{
    return false;
}
}

struct MockContainer {
    QString name;
    QString status;
    QString image;
    QString created;
    QString mode;
};
using MockContainers = QList<MockContainer>;
Q_DECLARE_METATYPE(MockContainer)
Q_DECLARE_METATYPE(MockContainers)

QDBusArgument &operator<<(QDBusArgument &argument, const MockContainer &container)
{
    argument.beginStructure();
    argument << container.name << container.status << container.image << container.created << container.mode;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator>>(const QDBusArgument &argument, MockContainer &container)
{
    argument.beginStructure();
    argument >> container.name >> container.status >> container.image >> container.created >> container.mode;
    argument.endStructure();
    return argument;
}

class MockManager : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kapsule.Manager")
public:
    int stopCalls = 0;
    int startCalls = 0;
    int deleteCalls = 0;
    bool stopForce = true;
    bool deleteForce = true;
    QString stopName;
    QString startName;
    QString deleteName;

    void complete(const QString &path, bool success, const QString &error = {})
    {
        auto message = QDBusMessage::createSignal(path, QStringLiteral("org.kde.kapsule.Operation"), QStringLiteral("Completed"));
        message << success << error;
        QDBusConnection::systemBus().send(message);
    }

public Q_SLOTS:
    MockContainers ListContainers()
    {
        return {{QStringLiteral("fixture"),
                 QStringLiteral("Stopped"),
                 QStringLiteral("images:fixture"),
                 QStringLiteral("2026-01-01T00:00:00Z"),
                 QStringLiteral("Default")}};
    }

    QDBusObjectPath StopContainer(const QString &name, bool force)
    {
        ++stopCalls;
        stopName = name;
        stopForce = force;
        return QDBusObjectPath(QStringLiteral("/org/kde/kapsule/operations/stop"));
    }

    QDBusObjectPath StartContainer(const QString &name)
    {
        ++startCalls;
        startName = name;
        return QDBusObjectPath(QStringLiteral("/org/kde/kapsule/operations/start"));
    }

    QDBusObjectPath DeleteContainer(const QString &name, bool force)
    {
        ++deleteCalls;
        deleteName = name;
        deleteForce = force;
        return QDBusObjectPath(QStringLiteral("/org/kde/kapsule/operations/delete"));
    }

    QString GetCreateSchema()
    {
        return QStringLiteral("{}");
    }
};

class KapsuleManagerTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase();
    void init();
    void cleanup();
    void removeWithoutForce();
    void staleRemovalIsRejected();
    void ownerChangeInvalidatesRemoval();
    void ownerChangeLeavesRemovalIndeterminate();
    void restartSuccess();
    void restartStopFailure();
    void restartStartFailure_data();
    void restartStartFailure();
    void restartServiceDisappears();
    void restartIndeterminateThenLateCompletion();

private:
    MockManager *mock = nullptr;
};

void KapsuleManagerTest::initTestCase()
{
    const QByteArray systemAddress = qgetenv("DBUS_SYSTEM_BUS_ADDRESS");
    QVERIFY2(!systemAddress.isEmpty() && systemAddress == qgetenv("DBUS_SESSION_BUS_ADDRESS"),
             "Run only under dbus-run-session with DBUS_SYSTEM_BUS_ADDRESS redirected to its private bus");
    qDBusRegisterMetaType<MockContainer>();
    qDBusRegisterMetaType<MockContainers>();
}

void KapsuleManagerTest::init()
{
    mock = new MockManager;
    auto bus = QDBusConnection::systemBus();
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerObject(QStringLiteral("/org/kde/kapsule"), mock, QDBusConnection::ExportAllSlots));
}

void KapsuleManagerTest::cleanup()
{
    auto bus = QDBusConnection::systemBus();
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    bus.unregisterService(QStringLiteral("org.kde.kapsule"));
    delete mock;
    mock = nullptr;
}

void KapsuleManagerTest::removeWithoutForce()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    QTRY_VERIFY_WITH_TIMEOUT(manager.inventoryReady(), 5000);
    QVERIFY(manager.containerExists(QStringLiteral("fixture")));
    const quint64 revision = manager.inventoryRevision();
    manager.requestDeleteContainer(QStringLiteral("fixture"), revision);
    QTRY_COMPARE_WITH_TIMEOUT(mock->deleteCalls, 1, 5000);
    QCOMPARE(mock->deleteName, QStringLiteral("fixture"));
    QCOMPARE(mock->deleteForce, false);
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/delete"), true);
    QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
    QCOMPARE(finished.at(0).at(0).toString(), QStringLiteral("fixture"));
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("remove"));
    QCOMPARE(finished.at(0).at(2).toBool(), true);
}

void KapsuleManagerTest::staleRemovalIsRejected()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    QTRY_VERIFY_WITH_TIMEOUT(manager.inventoryReady(), 5000);
    const quint64 previousRevision = manager.inventoryRevision();
    manager.refresh();
    QVERIFY(manager.inventoryRevision() > previousRevision);
    manager.requestDeleteContainer(QStringLiteral("fixture"), previousRevision);
    QCOMPARE(mock->deleteCalls, 0);
    QCOMPARE(finished.size(), 1);
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("remove"));
    QCOMPARE(finished.at(0).at(2).toBool(), false);
}

void KapsuleManagerTest::ownerChangeInvalidatesRemoval()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    QTRY_VERIFY_WITH_TIMEOUT(manager.inventoryReady(), 5000);
    const quint64 revision = manager.inventoryRevision();
    const quint64 generation = manager.serviceGeneration();
    QVERIFY(QDBusConnection::systemBus().unregisterService(QStringLiteral("org.kde.kapsule")));
    QTRY_VERIFY_WITH_TIMEOUT(manager.serviceGeneration() > generation, 5000);
    manager.requestDeleteContainer(QStringLiteral("fixture"), revision);
    QCOMPARE(mock->deleteCalls, 0);
    QCOMPARE(finished.size(), 1);
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("remove"));
    QCOMPARE(finished.at(0).at(2).toBool(), false);
}

void KapsuleManagerTest::ownerChangeLeavesRemovalIndeterminate()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    QSignalSpy indeterminate(&manager, &KapsuleManager::operationIndeterminate);
    QTRY_VERIFY_WITH_TIMEOUT(manager.inventoryReady(), 5000);
    manager.requestDeleteContainer(QStringLiteral("fixture"), manager.inventoryRevision());
    QTRY_COMPARE_WITH_TIMEOUT(mock->deleteCalls, 1, 5000);
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    QVERIFY(QDBusConnection::systemBus().unregisterService(QStringLiteral("org.kde.kapsule")));
    QTRY_COMPARE_WITH_TIMEOUT(indeterminate.size(), 1, 5000);
    QCOMPARE(indeterminate.at(0).at(0).toString(), QStringLiteral("fixture"));
    QCOMPARE(indeterminate.at(0).at(1).toString(), QStringLiteral("remove"));
    QVERIFY(!indeterminate.at(0).at(2).toString().isEmpty());
    QCOMPARE(finished.size(), 0);
}

void KapsuleManagerTest::restartSuccess()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    manager.restartContainer(QStringLiteral("fixture"));
    manager.restartContainer(QStringLiteral("fixture"));
    QTRY_COMPARE_WITH_TIMEOUT(mock->stopCalls, 1, 5000);
    QCOMPARE(mock->stopName, QStringLiteral("fixture"));
    QCOMPARE(mock->stopForce, false);
    QCOMPARE(mock->startCalls, 0);
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/stop"), true);
    QTRY_COMPARE_WITH_TIMEOUT(mock->startCalls, 1, 5000);
    QCOMPARE(mock->startName, QStringLiteral("fixture"));
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/start"), true);
    QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
    QCOMPARE(finished.at(0).at(0).toString(), QStringLiteral("fixture"));
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("restart"));
    QCOMPARE(finished.at(0).at(2).toBool(), true);
    QCOMPARE(mock->stopCalls, 1);
}

void KapsuleManagerTest::restartStopFailure()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    manager.restartContainer(QStringLiteral("fixture"));
    QTRY_COMPARE_WITH_TIMEOUT(mock->stopCalls, 1, 5000);
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/stop"), false, QStringLiteral("stop failed"));
    QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("restart"));
    QCOMPARE(finished.at(0).at(2).toBool(), false);
    QCOMPARE(finished.at(0).at(3).toString(), QStringLiteral("stop failed"));
    QCOMPARE(mock->startCalls, 0);
}

void KapsuleManagerTest::restartStartFailure_data()
{
    QTest::addColumn<QString>("error");
    QTest::addColumn<QString>("expected");
    QTest::newRow("with-message") << QStringLiteral("start failed") << QStringLiteral("The container was stopped but could not be started: start failed");
    QTest::newRow("without-message") << QString() << QStringLiteral("The container was stopped but could not be started.");
}

void KapsuleManagerTest::restartStartFailure()
{
    QFETCH(QString, error);
    QFETCH(QString, expected);
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    manager.restartContainer(QStringLiteral("fixture"));
    QTRY_COMPARE_WITH_TIMEOUT(mock->stopCalls, 1, 5000);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/stop"), true);
    QTRY_COMPARE_WITH_TIMEOUT(mock->startCalls, 1, 5000);
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/start"), false, error);
    QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("restart"));
    QCOMPARE(finished.at(0).at(2).toBool(), false);
    QCOMPARE(finished.at(0).at(3).toString(), expected);
}

void KapsuleManagerTest::restartServiceDisappears()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    QSignalSpy indeterminate(&manager, &KapsuleManager::operationIndeterminate);
    manager.restartContainer(QStringLiteral("fixture"));
    QTRY_COMPARE_WITH_TIMEOUT(mock->stopCalls, 1, 5000);
    QTest::qWait(50);
    QVERIFY(QDBusConnection::systemBus().unregisterService(QStringLiteral("org.kde.kapsule")));
    QTRY_COMPARE_WITH_TIMEOUT(indeterminate.size(), 1, 5000);
    QCOMPARE(indeterminate.at(0).at(0).toString(), QStringLiteral("fixture"));
    QCOMPARE(indeterminate.at(0).at(1).toString(), QStringLiteral("restart"));
    QVERIFY(!indeterminate.at(0).at(2).toString().isEmpty());
    QCOMPARE(finished.size(), 0);
    QCOMPARE(mock->startCalls, 0);
    manager.restartContainer(QStringLiteral("fixture"));
    QTest::qWait(50);
    QCOMPARE(mock->stopCalls, 1);
    QCOMPARE(mock->startCalls, 0);
}

void KapsuleManagerTest::restartIndeterminateThenLateCompletion()
{
    KapsuleManager manager;
    QSignalSpy finished(&manager, &KapsuleManager::operationFinished);
    QSignalSpy indeterminate(&manager, &KapsuleManager::operationIndeterminate);
    manager.restartContainer(QStringLiteral("fixture"));
    QTRY_COMPARE_WITH_TIMEOUT(mock->stopCalls, 1, 5000);
    QTest::qWait(50);
    auto *client = manager.findChild<KapsuleDbusClient *>();
    QVERIFY(client);
    QVERIFY(QMetaObject::invokeMethod(client,
                                      "operationIndeterminate",
                                      Qt::DirectConnection,
                                      Q_ARG(QString, QStringLiteral("fixture")),
                                      Q_ARG(QString, QStringLiteral("stop")),
                                      Q_ARG(QString, QStringLiteral("simulated timeout"))));
    QCOMPARE(indeterminate.size(), 1);
    QCOMPARE(indeterminate.at(0).at(1).toString(), QStringLiteral("restart"));
    QCOMPARE(mock->startCalls, 0);
    QCOMPARE(finished.size(), 0);
    manager.restartContainer(QStringLiteral("fixture"));
    QTest::qWait(50);
    QCOMPARE(mock->stopCalls, 1);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/stop"), true);
    QTRY_COMPARE_WITH_TIMEOUT(mock->startCalls, 1, 5000);
    QCOMPARE(finished.size(), 0);
    QTest::qWait(50);
    mock->complete(QStringLiteral("/org/kde/kapsule/operations/start"), true);
    QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
    QCOMPARE(finished.at(0).at(0).toString(), QStringLiteral("fixture"));
    QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("restart"));
    QCOMPARE(finished.at(0).at(2).toBool(), true);
}

QTEST_GUILESS_MAIN(KapsuleManagerTest)
#include "kapsulemanagertest.moc"
