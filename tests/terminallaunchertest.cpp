/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "terminallauncher.h"

#include <KShell>
#include <QProcessEnvironment>
#include <QTest>

class TerminalLauncherTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void probeUsesShellBuiltin();
    void probeNeverUsesWhich();
    void probeKeepsExecutableWithSpacesAsOneWord();
    void hostLaunchForwardsAvailableDisplays_data();
    void hostLaunchForwardsAvailableDisplays();
};

void TerminalLauncherTest::probeUsesShellBuiltin()
{
    const QStringList args = TerminalLauncher::hostProbeArguments(QStringLiteral("konsole"));
    QCOMPARE(args.size(), 4);
    QCOMPARE(args.at(0), QStringLiteral("--host"));
    QCOMPARE(args.at(1), QStringLiteral("sh"));
    QCOMPARE(args.at(2), QStringLiteral("-c"));
    QCOMPARE(KShell::splitArgs(args.at(3)), QStringList({QStringLiteral("command"), QStringLiteral("-v"), QStringLiteral("konsole")}));
}

void TerminalLauncherTest::probeNeverUsesWhich()
{
    const QStringList args = TerminalLauncher::hostProbeArguments(QStringLiteral("konsole"));
    QVERIFY(!args.contains(QStringLiteral("which")));
    QVERIFY(!args.at(3).contains(QStringLiteral("which")));
}

void TerminalLauncherTest::probeKeepsExecutableWithSpacesAsOneWord()
{
    const QString executable = QStringLiteral("/opt/my terminal/bin/konsole");
    const QStringList args = TerminalLauncher::hostProbeArguments(executable);
    const QStringList words = KShell::splitArgs(args.at(3));
    QCOMPARE(words.size(), 3);
    QCOMPARE(words.at(2), executable);
}

void TerminalLauncherTest::hostLaunchForwardsAvailableDisplays_data()
{
    QTest::addColumn<QString>("waylandDisplay");
    QTest::addColumn<QString>("display");
    QTest::addColumn<QStringList>("displayArguments");

    QTest::newRow("Wayland") << QStringLiteral("wayland-1") << QString() << QStringList{QStringLiteral("--env=WAYLAND_DISPLAY=wayland-1")};
    QTest::newRow("X11") << QString() << QStringLiteral(":2") << QStringList{QStringLiteral("--env=DISPLAY=:2")};
    QTest::newRow("both") << QStringLiteral("/run/user/1000/custom socket") << QStringLiteral(":0")
                         << QStringList{QStringLiteral("--env=WAYLAND_DISPLAY=/run/user/1000/custom socket"), QStringLiteral("--env=DISPLAY=:0")};
    QTest::newRow("neither") << QString() << QString() << QStringList{};
}

void TerminalLauncherTest::hostLaunchForwardsAvailableDisplays()
{
    QFETCH(QString, waylandDisplay);
    QFETCH(QString, display);
    QFETCH(QStringList, displayArguments);

    QProcessEnvironment environment;
    if (!waylandDisplay.isNull()) {
        environment.insert(QStringLiteral("WAYLAND_DISPLAY"), waylandDisplay);
    }
    environment.insert(QStringLiteral("DISPLAY"), display);
    environment.insert(QStringLiteral("QT_QPA_PLATFORM"), QStringLiteral("offscreen"));

    const QStringList terminalArguments{QStringLiteral("konsole"),
                                        QStringLiteral("--workdir"),
                                        QStringLiteral("/home/user/with spaces"),
                                        QStringLiteral("-e"),
                                        QStringLiteral("/usr/bin/env"),
                                        QStringLiteral("sh"),
                                        QStringLiteral("-c"),
                                        QStringLiteral("distrobox upgrade ubuntu && echo done")};
    QStringList expected{QStringLiteral("--host")};
    expected += displayArguments;
    expected << QStringLiteral("--");
    expected += terminalArguments;
    QCOMPARE(TerminalLauncher::hostLaunchArguments(terminalArguments, environment), expected);
}

QTEST_GUILESS_MAIN(TerminalLauncherTest)
#include "terminallaunchertest.moc"
