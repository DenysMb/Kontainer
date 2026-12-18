/*
    SPDX-License-Identifier: GPL-3.0-or-later
    SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
*/

#pragma once

#include <QString>

/**
 * @brief Action identifiers shared between C++ backends and QML.
 *
 * Defined in one header so a typo cannot silently disable an action: the
 * toolbar checks the same literals the backends advertise.
 */
namespace ContainerActions
{
inline constexpr auto Start = "start";
inline constexpr auto Stop = "stop";
inline constexpr auto Restart = "restart";
inline constexpr auto Terminal = "terminal";
inline constexpr auto Remove = "remove";
inline constexpr auto Create = "create";
inline constexpr auto Upgrade = "upgrade";
inline constexpr auto UpgradeAll = "upgradeAll";
inline constexpr auto Clone = "clone";
inline constexpr auto Assemble = "assemble";
inline constexpr auto ManageApplications = "manageApplications";
inline constexpr auto ManageBinaries = "manageBinaries";
inline constexpr auto InstallPackage = "installPackage";
inline constexpr auto OpenFileManager = "openFileManager";
inline constexpr auto ViewLogs = "viewLogs";
inline constexpr auto Stats = "stats";
}
