/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "kapsule/kapsuledbusclient.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVirtualObject>
#include <QSignalSpy>
#include <QTest>
#include <QTimer>

class ImageManagerMock : public QDBusVirtualObject
{
    Q_OBJECT
public:
    bool advertiseImages = true;
    bool wrongSignatures = false;
    bool listFails = false;
    bool operationFails = false;
    QString method;
    QVariantList arguments;
    int calls = 0;

    QString introspect(const QString &path) const override
    {
        Q_UNUSED(path)
        const QString correct = QStringLiteral(
            "<method name='ListImages'><arg type='s' direction='out'/></method>"
            "<method name='ImportImage'><arg type='s' direction='in'/><arg type='s' direction='in'/><arg type='o' direction='out'/></method>"
            "<method name='DeleteImage'><arg type='s' direction='in'/><arg type='o' direction='out'/></method>"
            "<method name='RefreshImages'><arg type='s' direction='in'/><arg type='o' direction='out'/></method>");
        const QString incorrect = QStringLiteral(
            "<method name='ListImages'><arg type='u' direction='out'/></method>"
            "<method name='ImportImage'><arg type='s' direction='in'/><arg type='o' direction='out'/></method>"
            "<method name='DeleteImage'><arg type='s' direction='in'/><arg type='s' direction='out'/></method>"
            "<method name='RefreshImages'><arg type='s' direction='in'/><arg type='s' direction='in'/><arg type='o' direction='out'/></method>");
        const QString managerImages = advertiseImages ? (wrongSignatures ? incorrect : correct) : QString();
        return QStringLiteral(
                   "<interface name='org.example.Unrelated'><method name='ListImages'/><method name='ImportImage'/>"
                   "<method name='DeleteImage'/><method name='RefreshImages'/></interface>"
                   "<interface name='org.kde.kapsule.Manager'><method name='GetCreateSchema'><arg type='s' direction='out'/></method>%1</interface>")
            .arg(managerImages);
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.interface() != QLatin1String("org.kde.kapsule.Manager")) {
            return false;
        }
        if (message.member() == QLatin1String("GetCreateSchema")) {
            return connection.send(message.createReply(QStringLiteral("{}")));
        }
        if (message.member() == QLatin1String("ListImages")) {
            ++calls;
            if (listFails) {
                return connection.send(message.createErrorReply(QStringLiteral("org.kde.kapsule.Error"), QStringLiteral("simulated list failure")));
            }
            return connection.send(message.createReply(QStringLiteral("[{\"fingerprint\":\"fixture-fingerprint\"}]")));
        }
        if (message.member() == QLatin1String("ImportImage") || message.member() == QLatin1String("DeleteImage")
            || message.member() == QLatin1String("RefreshImages")) {
            method = message.member();
            arguments = message.arguments();
            ++calls;
            if (operationFails) {
                return connection.send(message.createErrorReply(QStringLiteral("org.kde.kapsule.Error"), QStringLiteral("simulated operation failure")));
            }
            const QString path = QStringLiteral("/org/kde/kapsule/operations/image");
            const bool sent = connection.send(message.createReply(QVariant::fromValue(QDBusObjectPath(path))));
            QTimer::singleShot(30, this, [connection, path] {
                auto signal = QDBusMessage::createSignal(path, QStringLiteral("org.kde.kapsule.Operation"), QStringLiteral("Completed"));
                signal << true << QString();
                connection.send(signal);
            });
            return sent;
        }
        return false;
    }
};

class KapsuleImagesTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase();
    void unsupportedMethodsFailClosed();
    void wrongSignaturesFailClosed();
    void emptyInputsFailClosed();
    void listImages();
    void listError();
    void operationError();
    void imageOperations_data();
    void imageOperations();
};

void KapsuleImagesTest::initTestCase()
{
    const QByteArray address = qgetenv("DBUS_SYSTEM_BUS_ADDRESS");
    QVERIFY2(!address.isEmpty() && address == qgetenv("DBUS_SESSION_BUS_ADDRESS"), "Run only with an isolated D-Bus session redirected as the system bus");
}

void KapsuleImagesTest::unsupportedMethodsFailClosed()
{
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    mock.advertiseImages = false;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QSignalSpy changed(&client, &KapsuleDbusClient::dataChanged);
        QTRY_VERIFY_WITH_TIMEOUT(changed.size() > 0, 5000);
        QTest::qWait(100);
        QVERIFY(!client.supportsImageMethod(QStringLiteral("ListImages")));
        QVERIFY(!client.supportsImageMethod(QStringLiteral("ImportImage")));
        QVERIFY(!client.supportsImageMethod(QStringLiteral("DeleteImage")));
        QVERIFY(!client.supportsImageMethod(QStringLiteral("RefreshImages")));
        client.refreshImageList();
        QVERIFY(!client.imagesLoading());
        QVERIFY(!client.imagesError().isEmpty());
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        client.importImage(QStringLiteral("/fixture/image"), QStringLiteral("alias"));
        client.deleteImage(QStringLiteral("fingerprint"));
        client.refreshImage(QStringLiteral("alias"));
        QCOMPARE(finished.size(), 3);
        for (const auto &result : finished) {
            QVERIFY(!result.at(2).toBool());
            QVERIFY(!result.at(3).toString().isEmpty());
        }
        QCOMPARE(mock.calls, 0);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleImagesTest::wrongSignaturesFailClosed()
{
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    mock.wrongSignatures = true;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QSignalSpy changed(&client, &KapsuleDbusClient::dataChanged);
        QTRY_VERIFY_WITH_TIMEOUT(changed.size() > 0, 5000);
        QTest::qWait(100);
        QVERIFY(!client.supportsImageMethod(QStringLiteral("ListImages")));
        QVERIFY(!client.supportsImageMethod(QStringLiteral("ImportImage")));
        QVERIFY(!client.supportsImageMethod(QStringLiteral("DeleteImage")));
        QVERIFY(!client.supportsImageMethod(QStringLiteral("RefreshImages")));
        client.refreshImageList();
        QVERIFY(!client.imagesLoading());
        QVERIFY(!client.imagesError().isEmpty());
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        client.importImage(QStringLiteral("/fixture/image"), QStringLiteral("alias"));
        client.deleteImage(QStringLiteral("fingerprint"));
        client.refreshImage(QStringLiteral("alias"));
        QCOMPARE(finished.size(), 3);
        for (const auto &result : finished) {
            QVERIFY(!result.at(2).toBool());
            QVERIFY(!result.at(3).toString().isEmpty());
        }
        QCOMPARE(mock.calls, 0);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleImagesTest::emptyInputsFailClosed()
{
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QTRY_VERIFY_WITH_TIMEOUT(client.supportsImageMethod(QStringLiteral("ImportImage")), 5000);
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        client.importImage(QStringLiteral("  "), QStringLiteral("alias"));
        client.deleteImage(QString());
        client.refreshImage(QStringLiteral(" \t"));
        QCOMPARE(finished.size(), 3);
        QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("image-import"));
        QCOMPARE(finished.at(1).at(1).toString(), QStringLiteral("image-delete"));
        QCOMPARE(finished.at(2).at(1).toString(), QStringLiteral("image-refresh"));
        for (const auto &result : finished) {
            QVERIFY(!result.at(2).toBool());
            QVERIFY(!result.at(3).toString().isEmpty());
        }
        QCOMPARE(mock.calls, 0);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleImagesTest::listImages()
{
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QTRY_VERIFY_WITH_TIMEOUT(client.supportsImageMethod(QStringLiteral("ListImages")), 5000);
        client.refreshImageList();
        QVERIFY(client.imagesLoading());
        QTRY_VERIFY_WITH_TIMEOUT(!client.imagesLoading(), 5000);
        QCOMPARE(client.imagesJson(), QStringLiteral("[{\"fingerprint\":\"fixture-fingerprint\"}]"));
        QVERIFY(client.imagesError().isEmpty());
        QCOMPARE(mock.calls, 1);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleImagesTest::listError()
{
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    mock.listFails = true;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QTRY_VERIFY_WITH_TIMEOUT(client.supportsImageMethod(QStringLiteral("ListImages")), 5000);
        client.refreshImageList();
        QVERIFY(client.imagesLoading());
        QTRY_VERIFY_WITH_TIMEOUT(!client.imagesLoading(), 5000);
        QVERIFY(client.imagesJson().isEmpty());
        QVERIFY(client.imagesError().contains(QStringLiteral("simulated list failure")));
        QCOMPARE(mock.calls, 1);
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleImagesTest::operationError()
{
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    mock.operationFails = true;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QTRY_VERIFY_WITH_TIMEOUT(client.supportsImageMethod(QStringLiteral("DeleteImage")), 5000);
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        client.deleteImage(QStringLiteral("fixture-fingerprint"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
        QCOMPARE(mock.calls, 1);
        QCOMPARE(finished.at(0).at(0).toString(), QStringLiteral("fixture-fingerprint"));
        QCOMPARE(finished.at(0).at(1).toString(), QStringLiteral("image-delete"));
        QVERIFY(!finished.at(0).at(2).toBool());
        QVERIFY(finished.at(0).at(3).toString().contains(QStringLiteral("simulated operation failure")));
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

void KapsuleImagesTest::imageOperations_data()
{
    QTest::addColumn<QString>("method");
    QTest::addColumn<QString>("target");
    QTest::addColumn<QString>("action");
    QTest::addColumn<QVariantList>("arguments");
    QTest::newRow("import-alias") << QStringLiteral("ImportImage") << QStringLiteral("fixture-alias") << QStringLiteral("image-import")
                                  << QVariantList{QStringLiteral("/fixture/image directory"), QStringLiteral("fixture-alias")};
    QTest::newRow("import-no-alias") << QStringLiteral("ImportImage") << QStringLiteral("/fixture/image directory") << QStringLiteral("image-import")
                                     << QVariantList{QStringLiteral("/fixture/image directory"), QString()};
    QTest::newRow("delete") << QStringLiteral("DeleteImage") << QStringLiteral("fixture-fingerprint") << QStringLiteral("image-delete")
                            << QVariantList{QStringLiteral("fixture-fingerprint")};
    QTest::newRow("refresh") << QStringLiteral("RefreshImages") << QStringLiteral("fixture-alias") << QStringLiteral("image-refresh")
                             << QVariantList{QStringLiteral("fixture-alias")};
    QTest::newRow("refresh-all") << QStringLiteral("RefreshImages") << QStringLiteral("all") << QStringLiteral("image-refresh-all") << QVariantList{QString()};
}

void KapsuleImagesTest::imageOperations()
{
    QFETCH(QString, method);
    QFETCH(QString, target);
    QFETCH(QString, action);
    QFETCH(QVariantList, arguments);
    auto bus = QDBusConnection::systemBus();
    ImageManagerMock mock;
    QVERIFY(bus.registerService(QStringLiteral("org.kde.kapsule")));
    QVERIFY(bus.registerVirtualObject(QStringLiteral("/org/kde/kapsule"), &mock));
    {
        KapsuleDbusClient client;
        QTRY_VERIFY_WITH_TIMEOUT(client.supportsImageMethod(method), 5000);
        QSignalSpy finished(&client, &KapsuleDbusClient::operationFinished);
        if (method == QLatin1String("ImportImage")) {
            client.importImage(arguments.at(0).toString(), arguments.at(1).toString());
        } else if (method == QLatin1String("DeleteImage")) {
            client.deleteImage(arguments.at(0).toString());
        } else if (action == QLatin1String("image-refresh-all")) {
            client.refreshAllImages();
        } else {
            client.refreshImage(arguments.at(0).toString());
        }
        QTRY_COMPARE_WITH_TIMEOUT(finished.size(), 1, 5000);
        QCOMPARE(mock.calls, 1);
        QCOMPARE(mock.method, method);
        QCOMPARE(mock.arguments, arguments);
        QCOMPARE(finished.at(0).at(0).toString(), target);
        QCOMPARE(finished.at(0).at(1).toString(), action);
        QVERIFY(finished.at(0).at(2).toBool());
        QVERIFY(finished.at(0).at(3).toString().isEmpty());
    }
    bus.unregisterObject(QStringLiteral("/org/kde/kapsule"));
    QVERIFY(bus.unregisterService(QStringLiteral("org.kde.kapsule")));
}

QTEST_GUILESS_MAIN(KapsuleImagesTest)
#include "kapsuleimagestest.moc"
