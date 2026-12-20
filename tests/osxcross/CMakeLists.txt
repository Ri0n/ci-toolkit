cmake_minimum_required(VERSION 3.21)
project(OsxcrossSmoke LANGUAGES CXX)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core)
find_package(Qt6Keychain CONFIG REQUIRED)
add_library(smoke SHARED smoke.h smoke.cpp)
target_link_libraries(smoke PUBLIC Qt6::Core PRIVATE Qt6Keychain::Qt6Keychain)
add_executable(consumer main.cpp)
target_link_libraries(consumer PRIVATE smoke)
install(TARGETS smoke consumer LIBRARY DESTINATION lib RUNTIME DESTINATION bin)
# Deliberately pass only the toolchain path, as independent external dependencies do.
include(ExternalProject)
ExternalProject_Add(nested
    SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/nested"
    BINARY_DIR "${CMAKE_CURRENT_BINARY_DIR}/nested-build"
    CMAKE_ARGS "-DCMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}"
               "-DCMAKE_BUILD_TYPE=Release"
    INSTALL_COMMAND "")
install(FILES "${CMAKE_CURRENT_BINARY_DIR}/nested-build/libnested.dylib" DESTINATION lib)
