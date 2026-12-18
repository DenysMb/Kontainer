/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "kapsule/kapsuledbusclient.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QSignalSpy>
#include <QTest>
#include <QTimer>

class MockManager : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kapsule.Manager")
public:
    bool complete = true;
    bool success = false;
    bool earlyCompletion = true;
    QString removedName;
    bool removalForce = true;
    int removalCalls = 0;
    bool invalidRemovalPath = false;

    void emitInvalidRemovalCompletion()
    {
        auto signal = QDBusMessage::createSignal(QStringLiteral("/org/kde/kapsule/operations/2"),
                                                 QStringLiteral("org.kde.kapsule.Operation"),
                                                 QStringLiteral("Completed"));
        signal << QStringLiteral("invalid");
        QDBusConnection::systemBus().send(signal);
    }

    void emitRemovalCompletion()
    {
        auto signal = QDBusMessage::createSignal(QStringLiteral("/org/kde/kapsule/operations/2"),
                                                 QStringLiteral("org.kde.kapsule.Operation"),
                                                 QStringLiteral("Completed"));
        signal << success << (success ? QString() : QStringLiteral("simulated removal failure"));
        QDBusConnection::systemBus().send(signal);
    }

public Q_SLOTS:
    QDBusObjectPath DeleteContainer(const QString &name, bool force)
    {
        removedName = name;
        removalForce = force;
        ++removalCalls;
        if (complete) {
            if (earlyCompletion) {
                emitRemovalCompletion();
            } else {
                QTimer::singleShot(30, this, &MockManager::emitRemovalCompletion);
            }
        }
        return QDBusObjectPath(invalidRemovalPath ? QStringLiteral("/") : QStringLiteral("/org/kde/kapsule/operations/2"));
    }

    QDBusObjectPath StartContainer(const QString &)
    {
        const QString path = QStringLiteral("/org/kde/kapsule/operations/1");
        if (complete) {
            auto signal = QDBusMessage::createSignal(path, QStringLiteral("org.kde.kapsule.Operation"), QStringLiteral("Completed"));
            signal << success << QStringLiteral("operation failed");
            QDBusConnection::systemBus().send(signal);
        }
        return QDBusObjectPath(path);
    }
    QString GetCreateSchema()
    {
        return QStringLiteral("schema");
    }
};

class KapsuleDbusTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase();
    void removal_data();
    void removal();
    void invalidCompletionThenLateResult();
    void invalidOperationPath();
    void earlyFailure();
    void serviceDisappears();
    void missingService();
};

void KapsuleDbusTest::initTestCase()
{
    const QByteArray systemAddress = qgetenv("DBUS_SYSTEM_BUS_ADDRESS");
    QVERIFY2(!systemAddress.isEmpty() && systemAddress == qgetenv("DBUS_SESSION_BUS_ADDRESS"),
             "Run this test only with an isolated D-Bus session redirected as the system bus");
}

void KapsuleDbusTest::removal_data()
{
    QTest::addColumn<bool>("success");
    QTest::addColumn<bool>("earlyCompletion");
    QTest::newRow("success-early") << true << true;
    QTest::newRow("failure-early") << false << true;
    QTest::newRow("success-after-reply") << true << false;
    QTest::newRow("failure-after-reply") << false << false;
}

void KapsuleDbusTest::removal()
{
    QFETCH(bool, success);
    QFETCH(bool, earlyCompletion);
    auto bus = QDBusConnection::systemBus();
    MockManager manager;
    manager.success = success;
    manager.earlyCompletion = earlyCompletion;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerObject(QStringLiteral("/org/kde/kapsule"), &manager, QDBusConnection::ExportAllSlots));
    {
        KapsuleDbusClient client;
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        client.deleteContainer(QStringLiteral("fixture-container"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
        QCOMPARE(manager.removalCalls, 1);
        QCOMPARE(manager.removedName, QStringLiteral("fixture-container"));
        QCOMPARE(manager.removalForce, false);
        QCOMPARE(finished.at(0).at(0).toString(), QStringLiteral("fixture-container"));
        QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("remove"));
        QCOMPARE(finished.at(0).at(2).toBool(), success);
        QCOMPARE(finished.at(0).at(3).toString(), success ? QString() : QStringLiteral("simulated removal failure"));
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleDbusTest::invalidCompletionThenLateResult()
{
    auto bus = QDBusConnection::systemBus();
    MockManager manager;
    manager.complete = false;
    manager.success = true;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerObject(QStringLiteral("/org/kde/kapsule"), &manager, QDBusConnection::ExportAllSlots));
    {
        KapsuleDbusClient client;
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        QSignalSpy indeterminate(&client, &KapsuleDbusClient::operationIndeterminate);
        client.deleteContainer(QStringLiteral("fixture-container"));
        QTRY_COMPARE_WITH_TIMEOUT(manager.removalCalls, 1, 5000);
        QTest::qWait(50);
        manager.emitInvalidRemovalCompletion();
        QTRY_COMPARE_WITH_TIMEOUT(indeterminate.size(), 1, 5000);
        QCOMPARE(indeterminate.at(0).at(0).toString(), QStringLiteral("fixture-container"));
        QCOMPARE(indeterminate.at(0).at(1).toString(), QStringLiteral("remove"));
        QVERIFY(!indeterminate.at(0).at(2).toString().isEmpty());
        QCOMPARE(finished.size(), 0);
        manager.emitInvalidRemovalCompletion();
        QTest::qWait(50);
        QCOMPARE(indeterminate.size(), 1);
        manager.emitRemovalCompletion();
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toString(), QStringLiteral("fixture-container"));
        QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("remove"));
        QCOMPARE(finished.at(0).at(2).toBool(), true);
        QCOMPARE(indeterminate.size(), 1);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleDbusTest::invalidOperationPath()
{
    auto bus = QDBusConnection::systemBus();
    MockManager manager;
    manager.complete = false;
    manager.invalidRemovalPath = true;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerObject(QStringLiteral("/org/kde/kapsule"), &manager, QDBusConnection::ExportAllSlots));
    {
        KapsuleDbusClient client;
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        QSignalSpy indeterminate(&client, &KapsuleDbusClient::operationIndeterminate);
        client.deleteContainer(QStringLiteral("fixture-container"));
        QTRY_COMPARE_WITH_TIMEOUT(indeterminate.size(), 1, 5000);
        QCOMPARE(indeterminate.at(0).at(0).toString(), QStringLiteral("fixture-container"));
        QCOMPARE(indeterminate.at(0).at(1).toString(), QStringLiteral("remove"));
        QVERIFY(!indeterminate.at(0).at(2).toString().isEmpty());
        QCOMPARE(finished.size(), 0);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleDbusTest::earlyFailure()
{
    auto bus = QDBusConnection::systemBus();
    MockManager manager;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerObject(QStringLiteral("/org/kde/kapsule"), &manager, QDBusConnection::ExportAllSlots));
    {
        KapsuleDbusClient client;
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        client.startContainer(QStringLiteral("test"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
        QCOMPARE(finished.at(0).at(2).toBool(), false);
        QCOMPARE(finished.at(0).at(3).toString(), QStringLiteral("operation failed"));
        QTRY_COMPARE_WITH_TIMEOUT(client.createSchema(), QStringLiteral("schema"), 5000);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleDbusTest::serviceDisappears()
{
    auto bus = QDBusConnection::systemBus();
    MockManager manager;
    manager.complete = false;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerObject(QStringLiteral("/org/kde/kapsule"), &manager, QDBusConnection::ExportAllSlots));
    {
        KapsuleDbusClient client;
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        QSignalSpy indeterminate(&client, &KapsuleDbusClient::operationIndeterminate);
        client.startContainer(QStringLiteral("test"));
        QTest::qWait(100);
        QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
        QTRY_COMPARE_WITH_TIMEOUT(indeterminate.size(), 1, 5000);
        QCOMPARE(indeterminate.at(0).at(0).toString(), QStringLiteral("test"));
        QCOMPARE(indeterminate.at(0).at(1).toString(), QStringLiteral("start"));
        QVERIFY(!indeterminate.at(0).at(2).toString().isEmpty());
        QCOMPARE(finished.size(), 0);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
}

void KapsuleDbusTest::missingService()
{
    KapsuleDbusClient client;
    QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
    client.startContainer(QStringLiteral("test"));
    QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
    QCOMPARE(finished.at(0).at(2).toBool(), false);
    QTRY_VERIFY_WITH_TIMEOUT(!client.schemaError().isEmpty(), 5000);
}

QTEST_MAIN(KapsuleDbusTest)
#include "kapsuledbustest.moc"
