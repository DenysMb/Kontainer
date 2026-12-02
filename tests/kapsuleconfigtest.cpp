/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "kapsule/kapsuledbusclient.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDBusVirtualObject>
#include <QMap>
#include <QSignalSpy>
#include <QTest>
#include <QTimer>

using StringMap = QMap<QString, QString>;

class ConfigManagerMock : public QDBusVirtualObject
{
    Q_OBJECT
public:
    StringMap values;
    bool fail = false;
    bool delay = false;
    int calls = 0;
    int startCalls = 0;

    QString introspect(const QString &path) const override
    {
        Q_UNUSED(path)
        return QStringLiteral(
            "<interface name='org.kde.kapsule.Manager'>"
            "<method name='GetConfig'><arg type='a{ss}' direction='out'/></method>"
            "<method name='StartContainer'><arg type='s' direction='in'/><arg type='o' direction='out'/></method>"
            "<method name='GetCreateSchema'><arg type='s' direction='out'/></method>"
            "</interface>");
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.interface() != QLatin1String("org.kde.kapsule.Manager"))
            return false;
        if (message.member() == QLatin1String("GetCreateSchema"))
            return connection.send(message.createReply(QStringLiteral("{}")));
        if (message.member() == QLatin1String("StartContainer")) {
            ++startCalls;
            return connection.send(message.createReply(QVariant::fromValue(QDBusObjectPath(QStringLiteral("/org/kde/kapsule/operations/fixture")))));
        }
        if (message.member() != QLatin1String("GetConfig"))
            return false;
        ++calls;
        if (fail)
            return connection.send(message.createErrorReply(QStringLiteral("org.kde.kapsule.Error"), QStringLiteral("simulated configuration failure")));
        const auto reply = message.createReply(QVariant::fromValue(values));
        if (delay) {
            message.setDelayedReply(true);
            QTimer::singleShot(300, this, [connection, reply] {
                connection.send(reply);
            });
            return true;
        }
        return connection.send(reply);
    }
};

class KapsuleConfigTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase();
    void populatedConfig();
    void emptyConfig();
    void configFailure();
    void serviceDisappears();
    void ownerReplacementAllowsReentrantConfigRefresh();
};

void KapsuleConfigTest::initTestCase()
{
    const QByteArray systemAddress = qgetenv("DBUS_SYSTEM_BUS_ADDRESS");
    QVERIFY2(!systemAddress.isEmpty() && systemAddress == qgetenv("DBUS_SESSION_BUS_ADDRESS"),
             "Run only under dbus-run-session with a private system-bus address");
    qDBusRegisterMetaType<StringMap>();
}

void KapsuleConfigTest::populatedConfig()
{
    auto bus = QDBusConnection::systemBus();
    ConfigManagerMock mock;
    mock.values = {{QStringLiteral("fixture.key"), QStringLiteral("fixture value")}, {QStringLiteral("fixture.mode"), QStringLiteral("enabled")}};
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        client.refreshConfig();
        QVERIFY(client.configLoading());
        QTRY_VERIFY_WITH_TIMEOUT(!client.configLoading(), 5000);
        QCOMPARE(mock.calls, 1);
        QVERIFY2(client.configError().isEmpty(), qPrintable(client.configError()));
        QCOMPARE(client.configValues().size(), 2);
        QCOMPARE(client.configValues().value(QStringLiteral("fixture.key")).toString(), QStringLiteral("fixture value"));
        QCOMPARE(client.configValues().value(QStringLiteral("fixture.mode")).toString(), QStringLiteral("enabled"));
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleConfigTest::emptyConfig()
{
    auto bus = QDBusConnection::systemBus();
    ConfigManagerMock mock;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        client.refreshConfig();
        QVERIFY(client.configLoading());
        QTRY_VERIFY_WITH_TIMEOUT(!client.configLoading(), 5000);
        QCOMPARE(mock.calls, 1);
        QVERIFY2(client.configError().isEmpty(), qPrintable(client.configError()));
        QVERIFY(client.configValues().isEmpty());
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleConfigTest::configFailure()
{
    auto bus = QDBusConnection::systemBus();
    ConfigManagerMock mock;
    mock.values.insert(QStringLiteral("fixture"), QStringLiteral("stale"));
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        client.refreshConfig();
        QTRY_VERIFY_WITH_TIMEOUT(!client.configLoading(), 5000);
        QCOMPARE(client.configValues().value(QStringLiteral("fixture")).toString(), QStringLiteral("stale"));
        mock.fail = true;
        client.refreshConfig();
        QVERIFY(client.configLoading());
        QTRY_VERIFY_WITH_TIMEOUT(!client.configLoading(), 5000);
        QCOMPARE(mock.calls, 2);
        QVERIFY(client.configValues().isEmpty());
        QVERIFY(client.configError().contains(QStringLiteral("simulated configuration failure")));
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleConfigTest::serviceDisappears()
{
    auto bus = QDBusConnection::systemBus();
    ConfigManagerMock mock;
    mock.delay = true;
    mock.values = {{QStringLiteral("stale"), QStringLiteral("must not survive")}};
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        client.refreshConfig();
        QVERIFY(client.configLoading());
        QTRY_COMPARE_WITH_TIMEOUT(mock.calls, 1, 5000);
        QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
        QTRY_VERIFY_WITH_TIMEOUT(!client.configLoading(), 5000);
        QVERIFY(client.configValues().isEmpty());
        QTest::qWait(400);
        QVERIFY(client.configValues().isEmpty());
        QVERIFY(!client.configLoading());
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
}

void KapsuleConfigTest::ownerReplacementAllowsReentrantConfigRefresh()
{
    const QString service = QStringLiteral("org.kde.kapsule");
    const QString path = QStringLiteral("/org/kde/kapsule");
    const QString oldConnectionName = QStringLiteral("config-test-old-owner");
    const QString newConnectionName = QStringLiteral("config-test-new-owner");
    auto oldBus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, oldConnectionName);
    auto newBus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, newConnectionName);
    QVERIFY(oldBus.isConnected());
    QVERIFY(newBus.isConnected());
    ConfigManagerMock oldOwner;
    ConfigManagerMock newOwner;
    newOwner.values = {{QStringLiteral("owner"), QStringLiteral("new")}};
    QVERIFY(oldBus.registerVirtualObject(path, &oldOwner));
    QVERIFY(newBus.registerVirtualObject(path, &newOwner));
    auto registered = oldBus.interface()->registerService(service, QDBusConnectionInterface::DontQueueService, QDBusConnectionInterface::AllowReplacement);
    QVERIFY(registered.isValid());
    QCOMPARE(registered.value(), QDBusConnectionInterface::ServiceRegistered);
    {
        KapsuleDbusClient client;
        int reentrantCalls = 0;
        QSignalSpy indeterminate(&client, &KapsuleDbusClient::operationIndeterminate);
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        connect(&client,
                &KapsuleDbusClient::operationIndeterminate,
                &client,
                [&client, &reentrantCalls](const QString &name, const QString &action, const QString &) {
                    if (name == QLatin1String("fixture") && action == QLatin1String("start")) {
                        ++reentrantCalls;
                        client.refreshConfig();
                    }
                });
        client.startContainer(QStringLiteral("fixture"));
        QTRY_COMPARE_WITH_TIMEOUT(oldOwner.startCalls, 1, 5000);
        QTest::qWait(100);
        auto replaced =
            newBus.interface()->registerService(service, QDBusConnectionInterface::ReplaceExistingService, QDBusConnectionInterface::DontAllowReplacement);
        QVERIFY(replaced.isValid());
        QCOMPARE(replaced.value(), QDBusConnectionInterface::ServiceRegistered);
        QTRY_COMPARE_WITH_TIMEOUT(reentrantCalls, 1, 5000);
        QCOMPARE(indeterminate.size(), 1);
        QCOMPARE(finished.size(), 0);
        QTRY_COMPARE_WITH_TIMEOUT(newOwner.calls, 1, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(!client.configLoading(), 5000);
        QVERIFY2(client.configError().isEmpty(), qPrintable(client.configError()));
        QCOMPARE(client.configValues().value(QStringLiteral("owner")).toString(), QStringLiteral("new"));
        QTest::qWait(100);
        QCOMPARE(client.configValues().value(QStringLiteral("owner")).toString(), QStringLiteral("new"));
    }
    oldBus.unregisterObject(path);
    newBus.unregisterObject(path);
    QVERIFY(newBus.unregisterService(service));
    QDBusConnection::disconnectFromBus(oldConnectionName);
    QDBusConnection::disconnectFromBus(newConnectionName);
}

QTEST_GUILESS_MAIN(KapsuleConfigTest)
#include "kapsuleconfigtest.moc"
