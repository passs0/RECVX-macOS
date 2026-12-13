cmake_minimum_required(VERSION 3.20)
if(POLICY CMP0135)   # the dependencies are commit archives (pc/CMakeLists.txt): their files dated when extracted
    cmake_policy(SET CMP0135 NEW)
endif()
project(recvx_pc VERSION 0.8.4 LANGUAGES C CXX)   # the release version (pc/server reads it from here too)
if(APPLE)
    enable_language(OBJC)
endif()
include(cmake/version.cmake)

# The decomp's data files and code assume the EE's 32-bit pointers: the release game is 32-bit.
# RECVX_64BIT (experimental, docs/BUILDING.md "64-bit configuration") builds the 64-bit game, which
# converts the disc's 32-bit formats on load, with the platform layer, the server and the tests.
option(RECVX_64BIT "64-bit configuration" ON)
if(NOT RECVX_64BIT OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "macOS builds require a 64-bit compiler with RECVX_64BIT=ON")
endif()

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE RelWithDebInfo CACHE STRING "Debug, Release, RelWithDebInfo, MinSizeRel" FORCE)   # not -O0
endif()

set(RECVX_DECOMP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/decomp" CACHE PATH "recvx-decomp checkout")

enable_testing()
add_subdirectory(pc)
