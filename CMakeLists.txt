cmake_minimum_required(VERSION 3.22)
project(intercom-satellite VERSION 1.2.3 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Widgets Network WebSockets Multimedia LinguistTools Test)
find_package(PkgConfig REQUIRED)
pkg_check_modules(FFMPEG REQUIRED IMPORTED_TARGET libavcodec libavutil libswscale)
# Makes this app's self-signed certificate; Qt has no API for that.
pkg_check_modules(CRYPTO REQUIRED IMPORTED_TARGET libcrypto)

qt_standard_project_setup()

qt_add_executable(intercom-satellite
    src/main.cpp
    src/Wire.h src/Wire.cpp
    src/Peer.h
    src/CallState.h
    src/KioskList.h src/KioskList.cpp
    src/Config.h src/Config.cpp
    src/HttpServer.h src/HttpServer.cpp
    src/Tls.h src/Tls.cpp
    src/Discovery.h src/Discovery.cpp
    src/Log.h src/Log.cpp
    src/Relay.h src/Relay.cpp
    src/Audio.h src/Audio.cpp
    src/G722.h src/G722.cpp
    src/VideoCodec.h src/VideoCodec.cpp
    src/Camera.h src/Camera.cpp
    src/VideoLink.h src/VideoLink.cpp
    src/VideoRate.h
    src/Engine.h src/Engine.cpp
    src/Ringer.h src/Ringer.cpp
    src/MainWindow.h src/MainWindow.cpp
    src/CallView.h src/CallView.cpp
    src/FullScreenView.h src/FullScreenView.cpp
    src/SettingsDialog.h src/SettingsDialog.cpp
    src/HistoryDialog.h src/HistoryDialog.cpp
    src/Icons.h src/Icons.cpp
    src/Theme.h src/Theme.cpp
    src/Switch.h src/Switch.cpp
    resources/resources.qrc
)

qt_add_translations(intercom-satellite
    TS_FILES translations/intercom_de.ts
    RESOURCE_PREFIX /i18n
    LUPDATE_OPTIONS -no-obsolete)

target_compile_definitions(intercom-satellite PRIVATE APP_VERSION="${PROJECT_VERSION}")
target_link_libraries(intercom-satellite PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Network Qt6::WebSockets Qt6::Multimedia
    PkgConfig::FFMPEG PkgConfig::CRYPTO)

if(WIN32)
    # Windows takes the icon for the program from a resource inside the executable. The .ico is the
    # same picture the menu entry uses, drawn at the sizes Windows wants.
    enable_language(RC)
    target_sources(intercom-satellite PRIVATE packaging/windows/app.rc)
    target_include_directories(intercom-satellite PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/packaging/windows)
    # Started from the menu or at logon, an app should not bring a console window along. Run from a
    # terminal it still writes its --verbose log to that terminal, and 2> a file still captures it.
    set_target_properties(intercom-satellite PROPERTIES WIN32_EXECUTABLE TRUE)
endif()

include(GNUInstallDirs)
install(TARGETS intercom-satellite RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
# The menu entry, the icon in the hicolor theme and the compressed man page are Linux conventions;
# on Windows the installer carries the icon and there is no man path.
if(NOT WIN32)
    install(FILES packaging/intercom-satellite.desktop
            DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
    install(FILES resources/icons/intercom-satellite.svg
            DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
    # Compressed here, as Debian wants it, also for a plain cmake --install; dh_compress leaves a .gz as
    # it is.
    add_custom_command(
        OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/intercom-satellite.1.gz
        COMMAND gzip -9n -c ${CMAKE_CURRENT_SOURCE_DIR}/packaging/intercom-satellite.1
                > ${CMAKE_CURRENT_BINARY_DIR}/intercom-satellite.1.gz
        DEPENDS packaging/intercom-satellite.1)
    add_custom_target(manpage ALL DEPENDS ${CMAKE_CURRENT_BINARY_DIR}/intercom-satellite.1.gz)
    install(FILES ${CMAKE_CURRENT_BINARY_DIR}/intercom-satellite.1.gz
            DESTINATION ${CMAKE_INSTALL_MANDIR}/man1)
endif()

enable_testing()
qt_add_executable(wire-test tests/wire_test.cpp src/Wire.cpp src/Wire.h)
target_link_libraries(wire-test PRIVATE Qt6::Core)
add_test(NAME wire COMMAND wire-test)
qt_add_executable(relay-test tests/relay_test.cpp src/Relay.cpp src/Relay.h src/Log.cpp src/Log.h)
target_link_libraries(relay-test PRIVATE Qt6::Core Qt6::Network Qt6::WebSockets Qt6::Test)
add_test(NAME relay COMMAND relay-test)
qt_add_executable(g722-test tests/g722_test.cpp src/G722.cpp src/G722.h)
target_link_libraries(g722-test PRIVATE Qt6::Core Qt6::Test)
add_test(NAME g722 COMMAND g722-test)
qt_add_executable(video-rate-test tests/video_rate_test.cpp src/VideoRate.h)
target_link_libraries(video-rate-test PRIVATE Qt6::Core Qt6::Test)
add_test(NAME video-rate COMMAND video-rate-test)
qt_add_executable(kiosk-list-test tests/kiosk_list_test.cpp src/KioskList.cpp src/KioskList.h src/Peer.h)
target_link_libraries(kiosk-list-test PRIVATE Qt6::Core Qt6::Test)
add_test(NAME kiosk-list COMMAND kiosk-list-test)

if(WIN32)
    # Windows has no rpath, so the tests need the Qt binaries of this build in their path. Naming it
    # also keeps out other Qt versions: programs like HeadsetControl and KDE Connect ship their own
    # Qt6*.dll in directories that are on PATH. A packaged app is not affected by those, because
    # Windows loads the copy beside the executable first.
    set_tests_properties(wire relay g722 video-rate kiosk-list PROPERTIES
        ENVIRONMENT "PATH=$<TARGET_FILE_DIR:Qt6::Core>;$ENV{PATH}")
endif()
