#
# Write an SPDX 2.3 software bill of materials (SBOM) for an OpenSSL install tree:
# <INSTALL_DIR>/openssl.spdx.json
#
#   cmake -DINSTALL_DIR=<install tree> -DNAME=<install tree name> -DVERSION=<OpenSSL version>
#         -DSOURCE_URL=<source archive URL> -DSOURCE_SHA256=<source archive SHA256>
#         -P scripts/write-spdx.cmake
#
# The document describes the OpenSSL binary package (the install tree, with all its
# files and their checksums), generated from the OpenSSL source package (the source
# archive). See https://spdx.github.io/spdx-spec/v2.3/
#
cmake_minimum_required(VERSION 3.20)

foreach(var IN ITEMS INSTALL_DIR NAME VERSION SOURCE_URL SOURCE_SHA256)
  if("${${var}}" STREQUAL "")
    message(FATAL_ERROR "${var} is not set")
  endif()
endforeach()

set(spdx_file_name "openssl.spdx.json")
get_filename_component(source_file_name "${SOURCE_URL}" NAME)

# Escape a string for JSON
function(json_escape var)
  set(value "${${var}}")
  string(REPLACE "\\" "\\\\" value "${value}")
  string(REPLACE "\"" "\\\"" value "${value}")
  string(REPLACE "\r" "" value "${value}")
  string(REPLACE "\n" "\\n" value "${value}")
  string(REPLACE "\t" "\\t" value "${value}")
  set(${var} "${value}" PARENT_SCOPE)
endfunction()

# Build information, as a package comment
set(build_info "")
if(EXISTS "${INSTALL_DIR}/BUILD_INFO.txt")
  file(READ "${INSTALL_DIR}/BUILD_INFO.txt" build_info)
  string(STRIP "${build_info}" build_info)
endif()
json_escape(build_info)

# Files of the install tree, with their checksums. The package verification code is
# the SHA1 of the sorted SHA1 checksums of all files except the SPDX document itself.
file(GLOB_RECURSE files RELATIVE "${INSTALL_DIR}" "${INSTALL_DIR}/*")
list(REMOVE_ITEM files "${spdx_file_name}")
list(SORT files)
set(file_sha1_list "")
set(files_json "")
set(has_files_json "")
set(index 0)
foreach(file IN LISTS files)
  math(EXPR index "${index} + 1")
  file(SHA1 "${INSTALL_DIR}/${file}" sha1)
  file(SHA256 "${INSTALL_DIR}/${file}" sha256)
  list(APPEND file_sha1_list "${sha1}")
  set(file_id "SPDXRef-File-${index}")
  set(file_name "./${file}")
  json_escape(file_name)
  if(NOT files_json STREQUAL "")
    string(APPEND files_json ",")
    string(APPEND has_files_json ",")
  endif()
  string(APPEND has_files_json "\n        \"${file_id}\"")
  string(APPEND files_json "
    {
      \"SPDXID\": \"${file_id}\",
      \"fileName\": \"${file_name}\",
      \"checksums\": [
        { \"algorithm\": \"SHA1\", \"checksumValue\": \"${sha1}\" },
        { \"algorithm\": \"SHA256\", \"checksumValue\": \"${sha256}\" }
      ]
    }")
endforeach()
list(SORT file_sha1_list)
list(JOIN file_sha1_list "" file_sha1_concatenated)
string(SHA1 verification_code "${file_sha1_concatenated}")

string(TIMESTAMP created "%Y-%m-%dT%H:%M:%SZ" UTC)
set(cpe "cpe:2.3:a:openssl:openssl:${VERSION}:*:*:*:*:*:*:*")
set(purl "pkg:github/openssl/openssl@openssl-${VERSION}")

file(WRITE "${INSTALL_DIR}/${spdx_file_name}" "{
  \"spdxVersion\": \"SPDX-2.3\",
  \"dataLicense\": \"CC0-1.0\",
  \"SPDXID\": \"SPDXRef-DOCUMENT\",
  \"name\": \"${NAME}\",
  \"documentNamespace\": \"https://github.com/Slicer/Slicer-OpenSSL/spdx/${NAME}-${verification_code}\",
  \"creationInfo\": {
    \"created\": \"${created}\",
    \"creators\": [
      \"Organization: 3D Slicer\",
      \"Tool: Slicer-OpenSSL (https://github.com/Slicer/Slicer-OpenSSL)\"
    ]
  },
  \"packages\": [
    {
      \"SPDXID\": \"SPDXRef-Package-OpenSSL\",
      \"name\": \"OpenSSL\",
      \"versionInfo\": \"${VERSION}\",
      \"primaryPackagePurpose\": \"LIBRARY\",
      \"supplier\": \"Organization: 3D Slicer\",
      \"originator\": \"Organization: OpenSSL Foundation\",
      \"homepage\": \"https://www.openssl.org\",
      \"downloadLocation\": \"NOASSERTION\",
      \"filesAnalyzed\": true,
      \"packageVerificationCode\": { \"packageVerificationCodeValue\": \"${verification_code}\" },
      \"licenseConcluded\": \"Apache-2.0\",
      \"licenseDeclared\": \"Apache-2.0\",
      \"copyrightText\": \"NOASSERTION\",
      \"comment\": \"${build_info}\",
      \"externalRefs\": [
        { \"referenceCategory\": \"SECURITY\", \"referenceType\": \"cpe23Type\", \"referenceLocator\": \"${cpe}\" },
        { \"referenceCategory\": \"PACKAGE-MANAGER\", \"referenceType\": \"purl\", \"referenceLocator\": \"${purl}\" }
      ],
      \"hasFiles\": [${has_files_json}
      ]
    },
    {
      \"SPDXID\": \"SPDXRef-Package-OpenSSL-source\",
      \"name\": \"OpenSSL source\",
      \"versionInfo\": \"${VERSION}\",
      \"primaryPackagePurpose\": \"SOURCE\",
      \"supplier\": \"Organization: OpenSSL Foundation\",
      \"homepage\": \"https://www.openssl.org\",
      \"packageFileName\": \"${source_file_name}\",
      \"downloadLocation\": \"${SOURCE_URL}\",
      \"checksums\": [ { \"algorithm\": \"SHA256\", \"checksumValue\": \"${SOURCE_SHA256}\" } ],
      \"filesAnalyzed\": false,
      \"licenseConcluded\": \"Apache-2.0\",
      \"licenseDeclared\": \"Apache-2.0\",
      \"copyrightText\": \"NOASSERTION\",
      \"externalRefs\": [
        { \"referenceCategory\": \"SECURITY\", \"referenceType\": \"cpe23Type\", \"referenceLocator\": \"${cpe}\" },
        { \"referenceCategory\": \"PACKAGE-MANAGER\", \"referenceType\": \"purl\", \"referenceLocator\": \"${purl}\" }
      ]
    }
  ],
  \"files\": [${files_json}
  ],
  \"relationships\": [
    { \"spdxElementId\": \"SPDXRef-DOCUMENT\", \"relationshipType\": \"DESCRIBES\", \"relatedSpdxElement\": \"SPDXRef-Package-OpenSSL\" },
    { \"spdxElementId\": \"SPDXRef-Package-OpenSSL\", \"relationshipType\": \"GENERATED_FROM\", \"relatedSpdxElement\": \"SPDXRef-Package-OpenSSL-source\" }
  ]
}
")
list(LENGTH files file_count)
message(STATUS "Wrote ${INSTALL_DIR}/${spdx_file_name} (${file_count} files)")
