/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#include "terminallauncher.h"

#include <KShell>
#include <QTest>

class TerminalLauncherTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void probeUsesShellBuiltin();
    void probeNeverUsesWhich();
    void probeKeepsExecutableWithSpacesAsOneWord();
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

QTEST_GUILESS_MAIN(TerminalLauncherTest)
#include "terminallaunchertest.moc"
