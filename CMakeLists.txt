cmake_minimum_required(VERSION 3.25)

#
# This project allows to configure, build and archive OpenSSL install trees.
#
# The archives are uploaded to GitHub releases by the "Build OpenSSL for Windows"
# workflow (.github/workflows/build-windows.yml).
#

project(OpenSSL)
include(ExternalProject)

set(OPENSSL_VERSION "3.5.10" CACHE STRING "Version of OpenSSL to build")

# Use github archive instead of the one hosted on openssl.org because of CMake bug #13251
set(source_archive_1.1.1g_url "https://github.com/openssl/openssl/archive/OpenSSL_1_1_1g.tar.gz")
set(source_archive_1.1.1g_hash "SHA256=281e4f13142b53657bd154481e18195b2d477572fdffa8ed1065f73ef5a19777")

# Starting with OpenSSL 3, source archives are published as GitHub release assets.
set(source_archive_3.5.10_url "https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz")
set(source_archive_3.5.10_hash "SHA256=809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03")

set(version ${OPENSSL_VERSION})
if(NOT DEFINED source_archive_${version}_hash)
  message(FATAL_ERROR "OpenSSL version ${version} is not recognized by ${PROJECT_NAME} build system: "
                      "Variable 'source_archive_${version}_hash' is not defined !")
endif()
string(REPLACE "." "_" version_underscore ${version})
set(source_archive_name "OpenSSL_${version_underscore}")
math(EXPR bitness "${CMAKE_SIZEOF_VOID_P} * 8")

# Architecture, from the platform of the Visual Studio generator (-A option).
set(platform "${CMAKE_VS_PLATFORM_NAME}")
if(NOT platform)
  set(platform "${CMAKE_GENERATOR_PLATFORM}")
endif()
string(TOUPPER "${platform}" platform)
if(platform STREQUAL "ARM64")
  set(openssl_target "VC-WIN64-ARM")
  set(arch_name "arm64")
elseif(bitness EQUAL 64)
  set(openssl_target "VC-WIN64A")
  set(arch_name "x64")
else()
  set(openssl_target "VC-WIN32")
  set(arch_name "x86")
endif()

set(binary_archive_name "${source_archive_name}-install-msvc${MSVC_VERSION}-${arch_name}")
set(binary_archive_name_with_config "${binary_archive_name}-${CMAKE_BUILD_TYPE}")

find_program(PERL_COMMAND "Path to perl executable")
if(NOT PERL_COMMAND)
  message(FATAL_ERROR "PERL_COMMAND is not set !")
endif()

option(SUPERBUILD "Build ${proj} Debug and Release tree" ON)

# Assembly code makes cryptographic operations much faster: for example, it uses the
# AES and SHA instructions of the CPU (the table-based AES of the C code is also
# vulnerable to cache-timing attacks).
# On x86 and x64, it requires NASM (https://www.nasm.us): if NASM_COMMAND is not set
# then NASM is downloaded. On arm64, it requires clang-cl (from the "C++ Clang Compiler
# for Windows" component of Visual Studio, or from LLVM) for assembling: OpenSSL's
# VC-WIN64-ARM target has no assembly code, the VC-WIN64-CLANGASM-ARM target compiles
# with MSVC and assembles with clang-cl.
option(OPENSSL_NO_ASM "Build OpenSSL without assembly code" OFF)
set(NASM_COMMAND "" CACHE FILEPATH "NASM executable (downloaded if not set)")
if(NOT OPENSSL_NO_ASM AND NOT arch_name STREQUAL "arm64" AND NOT NASM_COMMAND)
  # Same NASM package and SHA512 as vcpkg uses, see
  # https://github.com/microsoft/vcpkg/blob/master/scripts/cmake/vcpkg_find_acquire_program(NASM).cmake
  set(nasm_version "3.01")
  set(nasm_urls
    "https://www.nasm.us/pub/nasm/releasebuilds/${nasm_version}/win64/nasm-${nasm_version}-win64.zip"
    "https://www.nasm.dev/pub/nasm/releasebuilds/${nasm_version}/win64/nasm-${nasm_version}-win64.zip"
    "https://vcpkg.github.io/assets/nasm/nasm-${nasm_version}-win64.zip"
    )
  set(nasm_sha512 "771c238ddb17c98d5736ccaba4ade1d1601d896f09e588489cb43a4f6381bc0ae14d1869f5316fe94f847f54867e65cf12665529b1e7ad88e5e7d3e162719a4f")
  set(nasm_dir "${CMAKE_BINARY_DIR}/nasm")
  set(nasm_archive "${nasm_dir}/nasm-${nasm_version}-win64.zip")
  foreach(url IN LISTS nasm_urls)
    if(EXISTS "${nasm_archive}")
      break()
    endif()
    message(STATUS "Downloading ${url}")
    file(DOWNLOAD "${url}" "${nasm_archive}.part" EXPECTED_HASH SHA512=${nasm_sha512} STATUS status)
    list(GET status 0 status_code)
    if(status_code EQUAL 0)
      file(RENAME "${nasm_archive}.part" "${nasm_archive}")
    else()
      file(REMOVE "${nasm_archive}.part")
      message(STATUS "Download failed: ${status}")
    endif()
  endforeach()
  if(NOT EXISTS "${nasm_archive}")
    message(FATAL_ERROR "Failed to download NASM. Set NASM_COMMAND to a NASM executable, "
      "or set OPENSSL_NO_ASM to ON.")
  endif()
  file(ARCHIVE_EXTRACT INPUT "${nasm_archive}" DESTINATION "${nasm_dir}")
  file(GLOB_RECURSE nasm_executable "${nasm_dir}/nasm.exe")
  if(NOT nasm_executable)
    message(FATAL_ERROR "nasm.exe not found in ${nasm_archive}")
  endif()
  set(NASM_COMMAND "${nasm_executable}" CACHE FILEPATH "NASM executable (downloaded if not set)" FORCE)
endif()
if(NOT OPENSSL_NO_ASM AND arch_name STREQUAL "arm64")
  find_program(CLANG_CL_COMMAND clang-cl
    PATHS
      "${CMAKE_GENERATOR_INSTANCE}/VC/Tools/Llvm/ARM64/bin"
      "${CMAKE_GENERATOR_INSTANCE}/VC/Tools/Llvm/x64/bin"
      "$ENV{ProgramFiles}/LLVM/bin"
    DOC "clang-cl, required for assembling OpenSSL's arm64 assembly code"
    )
  if(NOT CLANG_CL_COMMAND)
    message(FATAL_ERROR "clang-cl is required for building OpenSSL with assembly code for arm64. "
      "Install the \"C++ Clang Compiler for Windows\" component of Visual Studio or LLVM, "
      "set CLANG_CL_COMMAND, or set OPENSSL_NO_ASM to ON.")
  endif()
  set(openssl_target "VC-WIN64-CLANGASM-ARM")
endif()

set(proj ${PROJECT_NAME})

if(NOT SUPERBUILD)

  set(config_options
    no-tests
    --prefix=${CMAKE_BINARY_DIR}/${binary_archive_name_with_config}
    --openssldir=${CMAKE_BINARY_DIR}/${binary_archive_name_with_config}
    )
  if(OPENSSL_NO_ASM)
    list(APPEND config_options no-asm)
  endif()

  set(config "${openssl_target}")

  if(CMAKE_BUILD_TYPE STREQUAL "Debug")
    list(APPEND config_options "--debug")
  else()
    list(APPEND config_options "--release")
  endif()

  # Environment for building OpenSSL with nmake. With a Visual Studio generator, it is
  # the environment of the Visual Studio instance and architecture selected by CMake
  # (captured from vcvarsall.bat), so that no Visual Studio command prompt is needed.
  # With other generators (for example "NMake Makefiles"), the environment CMake was
  # started from is used.
  #
  # Path lists are passed with "|" instead of ";" (see LIST_SEPARATOR below), and only
  # the directories added by vcvarsall.bat are prepended to PATH, to keep the commands
  # short.
  set(build_env "")
  set(nmake_hints "")
  if(CMAKE_GENERATOR MATCHES "^Visual Studio" AND CMAKE_GENERATOR_INSTANCE)
    string(TOUPPER "${CMAKE_HOST_SYSTEM_PROCESSOR}" host_processor)
    if(host_processor STREQUAL "ARM64")
      set(vcvars_host "arm64")
    else()
      set(vcvars_host "amd64")
    endif()
    if(platform STREQUAL "ARM64")
      set(vcvars_target "arm64")
    elseif(bitness EQUAL 64)
      set(vcvars_target "amd64")
    else()
      set(vcvars_target "x86")
    endif()
    if(vcvars_host STREQUAL vcvars_target)
      set(vcvars_arch "${vcvars_host}")
    else()
      set(vcvars_arch "${vcvars_host}_${vcvars_target}")
    endif()
    file(TO_NATIVE_PATH "${CMAKE_GENERATOR_INSTANCE}/VC/Auxiliary/Build/vcvarsall.bat" vcvarsall)
    if(NOT EXISTS "${vcvarsall}")
      message(FATAL_ERROR "vcvarsall.bat not found: ${vcvarsall}")
    endif()
    execute_process(
      COMMAND cmd /c call ${vcvarsall} ${vcvars_arch} >nul 2>nul && set
      OUTPUT_VARIABLE vcvars_output
      RESULT_VARIABLE vcvars_result
      )
    if(NOT vcvars_result EQUAL 0)
      message(FATAL_ERROR "vcvarsall.bat ${vcvars_arch} failed (${vcvars_result})")
    endif()
    # One element per line ("|" stands for ";" inside the values).
    string(REPLACE ";" "|" vcvars_output "${vcvars_output}")
    string(REPLACE "\n" ";" vcvars_lines "${vcvars_output}")
    foreach(line IN LISTS vcvars_lines)
      string(STRIP "${line}" line)
      string(TOUPPER "${line}" line_upper)
      if(line_upper MATCHES "^PATH=")
        string(SUBSTRING "${line}" 5 -1 vcvars_path)
        # Directories added by vcvarsall.bat.
        set(current_path "$ENV{PATH}")
        string(REPLACE ";" "|" current_path "${current_path}")
        string(REPLACE "|" ";" vcvars_path_list "${vcvars_path}")
        string(REPLACE "|" ";" current_path_list "${current_path}")
        set(added_path "")
        foreach(dir IN LISTS vcvars_path_list)
          if(dir AND NOT dir IN_LIST current_path_list)
            list(APPEND added_path "${dir}")
            list(APPEND nmake_hints "${dir}")
          endif()
        endforeach()
        list(JOIN added_path "|" added_path)
        list(APPEND build_env --modify "PATH=path_list_prepend:${added_path}")
      elseif(line_upper MATCHES "^(INCLUDE|LIB|LIBPATH)=")
        list(APPEND build_env "${line}")
      endif()
    endforeach()
    if(NOT build_env MATCHES "INCLUDE=" OR NOT nmake_hints)
      message(FATAL_ERROR "The environment set by vcvarsall.bat ${vcvars_arch} was not found")
    endif()
  endif()
  find_program(NMAKE_COMMAND nmake HINTS ${nmake_hints} NO_CACHE)
  if(NOT NMAKE_COMMAND)
    message(FATAL_ERROR "nmake not found. Use a Visual Studio generator, or start CMake from a Visual Studio command prompt.")
  endif()
  # Assembler: OpenSSL's makefile runs "nasm" or "clang-cl.exe" from PATH
  set(assembler "none (no-asm)")
  set(assembler_command)
  if(NOT OPENSSL_NO_ASM)
    if(arch_name STREQUAL "arm64")
      set(assembler_command "${CLANG_CL_COMMAND}")
    else()
      set(assembler_command "${NASM_COMMAND}")
    endif()
    get_filename_component(assembler_dir "${assembler_command}" DIRECTORY)
    list(APPEND build_env --modify "PATH=path_list_prepend:${assembler_dir}")
    execute_process(COMMAND "${assembler_command}" --version
      OUTPUT_VARIABLE assembler ERROR_QUIET OUTPUT_STRIP_TRAILING_WHITESPACE)
    string(REGEX REPLACE "\n.*" "" assembler "${assembler}")
  endif()
  set(env_command ${CMAKE_COMMAND} -E env ${build_env} --)

  set(install_dir "${CMAKE_BINARY_DIR}/${binary_archive_name_with_config}")

  # Information about how the install tree was built, installed as BUILD_INFO.txt
  # together with OpenSSL's license (Apache License 2.0), which must be included
  # when the binaries are redistributed.
  # The install tree also gets an SPDX software bill of materials (openssl.spdx.json),
  # written after installation by scripts/write-spdx.cmake.
  set(build_info_options ${config_options})
  list(FILTER build_info_options EXCLUDE REGEX "^--(prefix|openssldir)=")
  list(JOIN build_info_options " " build_info_options)
  string(REGEX REPLACE "^SHA256=" "" source_sha256 "${source_archive_${version}_hash}")
  if(DEFINED ENV{GITHUB_RUN_ID})
    set(built_by "$ENV{GITHUB_SERVER_URL}/$ENV{GITHUB_REPOSITORY}/actions/runs/$ENV{GITHUB_RUN_ID} (commit $ENV{GITHUB_SHA})")
  else()
    set(built_by "local build")
  endif()
  set(build_info_file "${CMAKE_BINARY_DIR}/BUILD_INFO.txt")
  file(WRITE ${build_info_file}
"OpenSSL ${version}, ${CMAKE_BUILD_TYPE} build for Windows ${arch_name}

Source: ${source_archive_${version}_url}
Source SHA256: ${source_sha256}
Configure: perl Configure ${config} ${build_info_options}
Compiler: MSVC ${CMAKE_C_COMPILER_VERSION}
Assembler: ${assembler}
Built by: ${built_by}
Built with: https://github.com/Slicer/Slicer-OpenSSL
")

  # Build and install libraries, programs and headers, without documentation (the
  # "install" target also generates and installs HTML documentation). The makefile
  # uses the Perl that ran Configure.
  #
  # Python's "_ssl" extension expects "applink.c" in include/openssl, which OpenSSL
  # only installs for targets using OPENSSL_USE_APPLINK (not the case for the arm64 targets).
  ExternalProject_Add(${proj}
    URL "${source_archive_${version}_url}"
    URL_HASH "${source_archive_${version}_hash}"
    DOWNLOAD_DIR ${CMAKE_CURRENT_BINARY_DIR}
    SOURCE_DIR ${CMAKE_BINARY_DIR}/${proj}
    BUILD_IN_SOURCE 1
    LIST_SEPARATOR "|"
    CONFIGURE_COMMAND ${env_command} "${PERL_COMMAND}" Configure ${config} ${config_options}
    BUILD_COMMAND ${env_command} "${NMAKE_COMMAND}" build_sw
    INSTALL_COMMAND ${env_command} "${NMAKE_COMMAND}" install_sw install_ssldirs
      COMMAND ${CMAKE_COMMAND} -E copy_if_different <SOURCE_DIR>/ms/applink.c ${install_dir}/include/openssl/applink.c
      COMMAND ${CMAKE_COMMAND} -E copy_if_different <SOURCE_DIR>/LICENSE.txt ${build_info_file} ${install_dir}
      COMMAND ${CMAKE_COMMAND}
        -DINSTALL_DIR=${install_dir}
        -DNAME=${binary_archive_name_with_config}
        -DVERSION=${version}
        -DSOURCE_URL=${source_archive_${version}_url}
        -DSOURCE_SHA256=${source_sha256}
        -P ${CMAKE_SOURCE_DIR}/scripts/write-spdx.cmake
    )

  ExternalProject_Add_Step(${proj} create-archive
    COMMAND ${CMAKE_COMMAND} -E
      tar czvf ${binary_archive_name_with_config}.tar.gz ${binary_archive_name_with_config}
    DEPENDEES install
    )
  ExternalProject_Add_StepTargets(${proj} create-archive)

  if(DEFINED MULTICONFIG_DIR)
    ExternalProject_Add_Step(${proj} copy-into-multiconfig-dir
      COMMAND ${CMAKE_COMMAND} -E copy_directory
        ${CMAKE_BINARY_DIR}/${binary_archive_name_with_config}
        ${MULTICONFIG_DIR}/${CMAKE_BUILD_TYPE}
      DEPENDEES install
      )
    ExternalProject_Add_StepTargets(${proj} copy-into-multiconfig-dir)
  endif()

else()

  set(multiconfig_dir ${CMAKE_BINARY_DIR}/${binary_archive_name})
  file(MAKE_DIRECTORY ${multiconfig_dir})

  set(ep_cmake_cache_args
    -DPERL_COMMAND:FILEPATH=${PERL_COMMAND}
    -DSUPERBUILD:BOOL=OFF
    -DOPENSSL_NO_ASM:BOOL=${OPENSSL_NO_ASM}
    -DMULTICONFIG_DIR:PATH=${multiconfig_dir}
    )
  if(NASM_COMMAND)
    list(APPEND ep_cmake_cache_args -DNASM_COMMAND:FILEPATH=${NASM_COMMAND})
  endif()
  if(CLANG_CL_COMMAND)
    list(APPEND ep_cmake_cache_args -DCLANG_CL_COMMAND:FILEPATH=${CLANG_CL_COMMAND})
  endif()

  ExternalProject_Add(${proj}-Release
    DOWNLOAD_COMMAND ""
    SOURCE_DIR "${CMAKE_SOURCE_DIR}"
    BINARY_DIR "${CMAKE_BINARY_DIR}/${proj}-Release"
    CMAKE_CACHE_ARGS ${ep_cmake_cache_args} -DCMAKE_BUILD_TYPE:STRING=Release
    INSTALL_COMMAND ""
    )

  ExternalProject_Add(${proj}-Debug
    DOWNLOAD_COMMAND ""
    SOURCE_DIR "${CMAKE_SOURCE_DIR}"
    BINARY_DIR "${CMAKE_BINARY_DIR}/${proj}-Debug"
    CMAKE_CACHE_ARGS ${ep_cmake_cache_args} -DCMAKE_BUILD_TYPE:STRING=Debug
    INSTALL_COMMAND ""
    )

  ExternalProject_Add(${proj}-MultiConfig
    DOWNLOAD_COMMAND ""
    CONFIGURE_COMMAND ""
    BUILD_COMMAND
      ${CMAKE_COMMAND} -E chdir ${CMAKE_BINARY_DIR}
      ${CMAKE_COMMAND} -E tar czvf ${binary_archive_name}.tar.gz ${binary_archive_name}
    INSTALL_COMMAND ""
    DEPENDS
      ${proj}-Debug
      ${proj}-Release
    STEP_TARGETS build
    )

endif()
