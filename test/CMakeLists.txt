cmake_minimum_required(VERSION 3.20)

#
# Small program using an OpenSSL install tree, found with find_package(OpenSSL) as
# Slicer finds it. It prints the OpenSSL version, computes a SHA-256 digest and creates
# a TLS context.
#
# Usually run by scripts/test-openssl.cmake. Options:
#   OPENSSL_ROOT_DIR  install tree (bin, lib, include)
#   EXPECTED_VERSION  fail if the headers or the libraries are for another version
#

project(OpenSSLCheck C)

if(NOT OPENSSL_ROOT_DIR)
  message(FATAL_ERROR "Set OPENSSL_ROOT_DIR to the OpenSSL install tree to test")
endif()
find_package(OpenSSL REQUIRED)

# Only the install tree to test may be used, not an OpenSSL found elsewhere.
file(REAL_PATH "${OPENSSL_ROOT_DIR}" root)
foreach(path IN ITEMS "${OPENSSL_INCLUDE_DIR}" "${OPENSSL_CRYPTO_LIBRARY}" "${OPENSSL_SSL_LIBRARY}")
  file(REAL_PATH "${path}" real_path)
  string(FIND "${real_path}" "${root}/" position)
  if(NOT position EQUAL 0)
    message(FATAL_ERROR "find_package(OpenSSL) found ${path}, which is not in ${OPENSSL_ROOT_DIR}")
  endif()
endforeach()
message(STATUS "OpenSSL ${OPENSSL_VERSION}: ${OPENSSL_CRYPTO_LIBRARY} ${OPENSSL_SSL_LIBRARY}")

if(EXPECTED_VERSION AND NOT OPENSSL_VERSION STREQUAL EXPECTED_VERSION)
  message(FATAL_ERROR "The headers are for OpenSSL ${OPENSSL_VERSION}, not ${EXPECTED_VERSION}")
endif()

add_executable(check check.c)
target_link_libraries(check PRIVATE OpenSSL::SSL OpenSSL::Crypto)

if(WIN32)
  # The DLLs are found next to the program.
  file(GLOB dlls "${OPENSSL_ROOT_DIR}/bin/*.dll")
  if(NOT dlls)
    message(FATAL_ERROR "No DLLs in ${OPENSSL_ROOT_DIR}/bin")
  endif()
  add_custom_command(TARGET check POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different ${dlls} $<TARGET_FILE_DIR:check>
    )
endif()

enable_testing()
add_test(NAME check COMMAND check)
if(EXPECTED_VERSION)
  string(REPLACE "." "\\." version_regex "${EXPECTED_VERSION}")
  set_tests_properties(check PROPERTIES PASS_REGULAR_EXPRESSION "OpenSSL ${version_regex} .*SHA-256 and TLS context OK")
else()
  set_tests_properties(check PROPERTIES PASS_REGULAR_EXPRESSION "SHA-256 and TLS context OK")
endif()
