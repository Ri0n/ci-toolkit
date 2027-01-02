cmake_minimum_required(VERSION 3.22)
project(AndroidStaticSmoke LANGUAGES CXX)
find_package(Qt6 6.12.1 EXACT REQUIRED COMPONENTS Core Gui Network Xml Svg Qml Quick QuickControls2 Multimedia WebSockets Sql)
qt_standard_project_setup(REQUIRES 6.5)
qt_add_executable(smoke main.cpp "${QT6_INSTALL_PREFIX}/AndroidJni.cpp")
qt_add_qml_module(smoke URI Smoke QML_FILES Main.qml)
target_link_libraries(smoke PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Multimedia Qt6::Svg Qt6::Xml Qt6::WebSockets Qt6::Sql)
qt_import_plugins(smoke EXCLUDE_BY_TYPE qmltooling
    INCLUDE_BY_TYPE platforms Qt6::QAndroidIntegrationPlugin
    INCLUDE_BY_TYPE tls Qt6::QTlsBackendOpenSSLPlugin
    INCLUDE_BY_TYPE sqldrivers Qt6::QSQLiteDriverPlugin
    INCLUDE_BY_TYPE multimedia Qt6::QAndroidMediaPlugin Qt6::QFFmpegMediaPlugin)
target_link_options(smoke PRIVATE "-Wl,--gc-sections,--version-script=${QT6_INSTALL_PREFIX}/android.map,-Map=${CMAKE_BINARY_DIR}/app.map")
