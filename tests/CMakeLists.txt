# SPDX-FileCopyrightText: 2025 Denys Madureira <denysmb@zoho.com>
# SPDX-License-Identifier: GPL-3.0-or-later

add_executable(containertest
    containertest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/containers/containerhub.cpp
    ${CMAKE_SOURCE_DIR}/src/core/containers/containerhub.h
)

target_include_directories(containertest
    PRIVATE
    ${CMAKE_SOURCE_DIR}/src
    ${CMAKE_SOURCE_DIR}/src/core
)

target_link_libraries(containertest
    PRIVATE
    Qt6::Core
    Qt6::Test
)

add_test(NAME containertest COMMAND containertest)

add_executable(distroboxstoragetest
    distroboxstoragetest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/distroboxstorage.cpp
)
target_include_directories(distroboxstoragetest PRIVATE ${CMAKE_SOURCE_DIR}/src/core)
target_link_libraries(distroboxstoragetest PRIVATE Qt6::Core Qt6::Test KF6::CoreAddons)
add_test(NAME distroboxstoragetest COMMAND distroboxstoragetest)

add_executable(terminallaunchertest
    terminallaunchertest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/terminallauncher.cpp
    ${CMAKE_SOURCE_DIR}/src/core/terminallauncher.h
)
target_include_directories(terminallaunchertest PRIVATE ${CMAKE_SOURCE_DIR}/src/core)
target_link_libraries(terminallaunchertest PRIVATE Qt6::Core Qt6::Test KF6::CoreAddons KF6::ConfigCore KF6::Service)
add_test(NAME terminallaunchertest COMMAND terminallaunchertest)

find_program(QML_TEST_RUNNER qmltestrunner HINTS "${QT6_INSTALL_PREFIX}/libexec" /usr/lib/qt6/bin)
if(QML_TEST_RUNNER)
    add_test(NAME create_dialog_geometry COMMAND ${QML_TEST_RUNNER} -input ${CMAKE_CURRENT_SOURCE_DIR}/tst_create_dialog_geometry.qml)
    add_test(NAME remove_dialog COMMAND ${QML_TEST_RUNNER} -input ${CMAKE_SOURCE_DIR}/tests/tst_remove_dialog.qml)
    add_test(NAME main_global_drawer COMMAND ${QML_TEST_RUNNER} -input ${CMAKE_SOURCE_DIR}/tests/tst_main_global_drawer.qml)
    add_test(NAME kapsule_images_dialog COMMAND ${QML_TEST_RUNNER} -input ${CMAKE_SOURCE_DIR}/tests/tst_kapsule_images_dialog.qml)
    add_test(NAME kapsule_config_dialog COMMAND ${QML_TEST_RUNNER} -input ${CMAKE_SOURCE_DIR}/tests/tst_kapsule_config_dialog.qml)
    add_test(NAME container_card_storage COMMAND ${QML_TEST_RUNNER} -input ${CMAKE_SOURCE_DIR}/tests/tst_container_card_storage.qml)
    set_tests_properties(create_dialog_geometry remove_dialog main_global_drawer kapsule_images_dialog kapsule_config_dialog container_card_storage PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
endif()

add_executable(kapsuledbustest
    kapsuledbustest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.h
)
target_include_directories(kapsuledbustest PRIVATE ${CMAKE_SOURCE_DIR}/src/core)
target_link_libraries(kapsuledbustest PRIVATE Qt6::Core Qt6::DBus Qt6::Test)
add_executable(kapsuleconfigtest
    kapsuleconfigtest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.h
)
target_include_directories(kapsuleconfigtest PRIVATE ${CMAKE_SOURCE_DIR}/src/core)
target_link_libraries(kapsuleconfigtest PRIVATE Qt6::Core Qt6::DBus Qt6::Test)

add_executable(kapsuleimagestest
    kapsuleimagestest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.h
)
target_include_directories(kapsuleimagestest PRIVATE ${CMAKE_SOURCE_DIR}/src/core)
target_link_libraries(kapsuleimagestest PRIVATE Qt6::Core Qt6::DBus Qt6::Test)

add_executable(kapsulemanagertest
    kapsulemanagertest.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsulemanager.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsulemanager.h
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.cpp
    ${CMAKE_SOURCE_DIR}/src/core/kapsule/kapsuledbusclient.h
)
target_include_directories(kapsulemanagertest PRIVATE ${CMAKE_SOURCE_DIR}/src/core)
target_link_libraries(kapsulemanagertest PRIVATE Qt6::Core Qt6::DBus Qt6::Test KF6::CoreAddons)
find_program(DBUS_RUN_SESSION dbus-run-session)
if(DBUS_RUN_SESSION)
    add_test(NAME kapsuleconfigtest COMMAND ${DBUS_RUN_SESSION} -- sh -c
        "export DBUS_SYSTEM_BUS_ADDRESS=\"$DBUS_SESSION_BUS_ADDRESS\"; exec \"$1\"" sh $<TARGET_FILE:kapsuleconfigtest>)
    add_test(NAME kapsuleimagestest COMMAND ${DBUS_RUN_SESSION} -- sh -c
        "export DBUS_SYSTEM_BUS_ADDRESS=\"$DBUS_SESSION_BUS_ADDRESS\"; exec \"$1\"" sh $<TARGET_FILE:kapsuleimagestest>)
    add_test(NAME kapsulemanagertest COMMAND ${DBUS_RUN_SESSION} -- sh -c
        "export DBUS_SYSTEM_BUS_ADDRESS=\"$DBUS_SESSION_BUS_ADDRESS\"; exec \"$1\"" sh $<TARGET_FILE:kapsulemanagertest>)
    add_test(NAME kapsuledbustest COMMAND ${DBUS_RUN_SESSION} -- sh -c
        "export DBUS_SYSTEM_BUS_ADDRESS=\"$DBUS_SESSION_BUS_ADDRESS\"; exec \"$1\"" sh $<TARGET_FILE:kapsuledbustest>)
endif()
