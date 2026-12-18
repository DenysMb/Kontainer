/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2026 Denys Madureira <denysmb@zoho.com>
*/

#include "packageinstallcommand.h"

#include <QTest>

using namespace Qt::Literals::StringLiterals;

class PackageInstallCommandTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void azureLinux_data();
    void azureLinux();
};

void PackageInstallCommandTest::azureLinux_data()
{
    QTest::addColumn<QString>("image");
    QTest::addColumn<bool>("supportsDnf");

    QTest::newRow("version 4") << u"mcr.microsoft.com/azurelinux/core:4"_s << true;
    QTest::newRow("dated arm64 build") << u"mcr.microsoft.com/azurelinux/core:4-2026101201-arm64"_s << true;
    QTest::newRow("tag and digest")
        << u"mcr.microsoft.com/azurelinux/core:4@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"_s << true;
    QTest::newRow("version 3") << u"mcr.microsoft.com/azurelinux/base/core:3.0"_s << false;
    QTest::newRow("distroless") << u"mcr.microsoft.com/azurelinux/core:4-2026101201-distroless"_s << false;
    QTest::newRow("untagged") << u"mcr.microsoft.com/azurelinux/core"_s << false;
    QTest::newRow("different major") << u"mcr.microsoft.com/azurelinux/core:40"_s << false;
}

void PackageInstallCommandTest::azureLinux()
{
    QFETCH(QString, image);
    QFETCH(bool, supportsDnf);

    const auto command = PackageInstallCommand::forImage(image, u"/tmp/example.rpm"_s);
    QCOMPARE(command.has_value(), supportsDnf);
    if (supportsDnf) {
        QCOMPARE(*command, u"sudo dnf install /tmp/example.rpm"_s);
    }
}

QTEST_GUILESS_MAIN(PackageInstallCommandTest)
#include "packageinstallcommandtest.moc"
