# Distributed under the OSI-approved BSD 3-Clause License.  See accompanying
# file LICENSE.rst or https://cmake.org/licensing for details.

cmake_minimum_required(VERSION 4.5.1)

# Reject any attempt to use a toolchain file. We must not use one because
# we could be downloading it here. If the CMAKE_TOOLCHAIN_FILE environment
# variable is set, the cache variable will have been initialized from it.
unset(CMAKE_TOOLCHAIN_FILE CACHE)
unset(ENV{CMAKE_TOOLCHAIN_FILE})

# We name the project and the target for the ExternalProject_Add() call
# to something that will highlight to the user what we are working on if
# something goes wrong and an error message is produced.

project(miniupnpc-populate NONE)



include(ExternalProject)
ExternalProject_Add(miniupnpc-populate
                     "UPDATE_DISCONNECTED" "False" "DOWNLOAD_EXTRACT_TIMESTAMP" "FALSE" "EXTERNALPROJECT_INTERNAL_ARGUMENT_SEPARATOR" "URL" "https://github.com/miniupnp/miniupnp/archive/bf4215a7574f88aa55859db9db00e3ae58cf42d6.tar.gz" "URL_HASH" "SHA256=213a37a83f1b77a3c4f90b4dad70a5d2460d1b1042d3b0b4aef20234ae809add" "SOURCE_SUBDIR" "miniupnpc"
                    SOURCE_DIR          "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/miniupnpc-src"
                    BINARY_DIR          "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/miniupnpc-build"
                    CONFIGURE_COMMAND   ""
                    BUILD_COMMAND       ""
                    INSTALL_COMMAND     ""
                    TEST_COMMAND        ""
                    USES_TERMINAL_DOWNLOAD  YES
                    USES_TERMINAL_UPDATE    YES
                    USES_TERMINAL_PATCH     YES
)


