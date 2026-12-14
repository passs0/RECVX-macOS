#
# Internal file for GetGitRevisionDescription.cmake
#
# Requires CMake 2.6 or newer (uses the 'function' command)
#
# Original Author:
# 2009-2010 Ryan Pavlik <rpavlik@iastate.edu> <abiryan@ryand.net>
# http://academic.cleardefinition.com
# Iowa State University HCI Graduate Program/VRAC
#
# Copyright 2009-2012, Iowa State University
# Copyright 2011-2015, Contributors
# Distributed under the Boost Software License, Version 1.0.
# (See accompanying file LICENSE_1_0.txt or copy at
# http://www.boost.org/LICENSE_1_0.txt)
# SPDX-License-Identifier: BSL-1.0

set(HEAD_HASH)

file(READ "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/HEAD" HEAD_CONTENTS LIMIT 1024)

string(STRIP "${HEAD_CONTENTS}" HEAD_CONTENTS)
if(HEAD_CONTENTS MATCHES "ref")
	# named branch
	string(REPLACE "ref: " "" HEAD_REF "${HEAD_CONTENTS}")
	if(EXISTS "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/${HEAD_REF}")
		configure_file("/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/${HEAD_REF}" "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/head-ref" COPYONLY)
	elseif(EXISTS "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/packed-refs")
		configure_file("/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/packed-refs" "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/packed-refs" COPYONLY)
		file(READ "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/packed-refs" PACKED_REFS)
		if(${PACKED_REFS} MATCHES "([0-9a-z]*) ${HEAD_REF}")
			set(HEAD_HASH "${CMAKE_MATCH_1}")
		endif()
	elseif(EXISTS "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/reftable/tables.list")
		configure_file("/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/reftable/tables.list" "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/reftable-tables.list" COPYONLY)
	endif()
else()
	# detached HEAD
	configure_file("/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/.git/HEAD" "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/head-ref" COPYONLY)
endif()

if(NOT HEAD_HASH AND EXISTS "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/head-ref")
	file(READ "/Users/pascal/.gemini/antigravity/scratch/RECVX-macOS/build/_deps/sdl3-build/CMakeFiles/git-data/head-ref" HEAD_HASH LIMIT 1024)
	string(STRIP "${HEAD_HASH}" HEAD_HASH)
endif()
