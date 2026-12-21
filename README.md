
# Slicer-OpenSSL

Pre-built OpenSSL packages for Windows (x64 and arm64), used by [3D Slicer](https://github.com/Slicer/Slicer).

OpenSSL is built from source with [CMakeLists.txt](CMakeLists.txt). The [Build OpenSSL for Windows](.github/workflows/build-windows.yml)
workflow, for x64 and arm64:

* builds Release and Debug install trees (OpenSSL's `build_sw`/`install_sw` targets: libraries, programs and headers,
  without the HTML documentation) with Strawberry Perl, which it downloads if the runner has none
* tests both install trees with [scripts/test-openssl.cmake](scripts/test-openssl.cmake) (see below)
* when started manually with "publish" checked, uploads the three archives per architecture to the release named after
  the OpenSSL version, and lists all archives of the release with their SHA256 and MD5 in the release description

A build takes about 25 minutes for x64 and 35 minutes for arm64 on GitHub's runners.

The [sources release](https://github.com/Slicer/Slicer-OpenSSL/releases/tag/sources) contains OpenSSL 1.0 and 1.1
source archives, some of them patched. Slicer versions that use OpenSSL 1.1 download them to build OpenSSL from source
on Linux and macOS, so they must be kept. Since OpenSSL 3, OpenSSL publishes its source archives with their SHA256 as
GitHub release assets ([OpenSSL releases](https://github.com/openssl/openssl/releases)). This repository and Slicer
download them from there, so they are not copied to the sources release. The SBOM of each package records the source
archive URL and SHA256.

## Publish a new version

1. Add the source archive URL and SHA256 of the new version to [CMakeLists.txt](CMakeLists.txt)
   (`source_archive_<version>_url` and `source_archive_<version>_hash`; OpenSSL 3 source archives and their SHA256
   are published in the [OpenSSL releases](https://github.com/openssl/openssl/releases)), update the default version
   in [the workflow](.github/workflows/build-windows.yml), and check that the workflow succeeds in a pull request.
2. After merging, run the workflow manually (Actions tab, "Build OpenSSL for Windows", "Run workflow") with "publish" checked.
3. Update the package URLs and SHA256 checksums (listed in the release description) in Slicer's
   `SuperBuild/External_OpenSSL.cmake`.

## Archives

For each architecture, three archives are uploaded to the release named after the OpenSSL version:

* `OpenSSL_<OPENSSL_VERSION>-install-msvc<MSVC_VERSION>-<ARCH>-Debug.tar.gz`: Debug install tree
* `OpenSSL_<OPENSSL_VERSION>-install-msvc<MSVC_VERSION>-<ARCH>-Release.tar.gz`: Release install tree
* `OpenSSL_<OPENSSL_VERSION>-install-msvc<MSVC_VERSION>-<ARCH>.tar.gz`: both, in `Debug` and `Release` folders (used by Slicer)

where

* `<OPENSSL_VERSION>` is the OpenSSL version with `_` instead of `.`, for example `3_5_10`
* `<MSVC_VERSION>` is the [version of the Visual Studio compiler](https://cmake.org/cmake/help/latest/variable/MSVC_VERSION.html)
  on the runner, for example `1944` for x64 on `windows-2022`. OpenSSL has a C interface and uses the dynamic C runtime
  (`/MD`), so the packages can be used with any later version of Visual Studio.
* `<ARCH>` is `x64`, `arm64` or `x86`

For example: `OpenSSL_3_5_10-install-msvc1944-x64.tar.gz`, `OpenSSL_3_5_10-install-msvc1952-arm64.tar.gz`.

The install trees contain:

* DLLs with OpenSSL's standard names, for example `libcrypto-3-x64.dll` and `libssl-3-x64.dll` for x64,
  `libcrypto-3-arm64.dll` and `libssl-3-arm64.dll` for arm64
* `include/openssl/applink.c` for all architectures (required by Python's `_ssl` module)
* `LICENSE.txt`: OpenSSL's license (Apache License 2.0), which must be included when the binaries are redistributed
* `BUILD_INFO.txt`: the source archive URL and SHA256, the OpenSSL `Configure` options, the compiler version and the
  workflow run that built the install tree
* `openssl.spdx.json`: software bill of materials (SBOM) in [SPDX 2.3](https://spdx.github.io/spdx-spec/v2.3/) format,
  written by [scripts/write-spdx.cmake](scripts/write-spdx.cmake). It describes the OpenSSL package (version, license,
  CPE and package URL for vulnerability scanners, the build information) with the SHA1 and SHA256 checksums of all
  files of the install tree, and the source archive it was built from (URL and SHA256). The workflow validates it with
  the official SPDX validator ([spdx-tools](https://github.com/spdx/tools-python)).

OpenSSL is built with its assembly code (unlike the earlier releases), which uses the AES and SHA instructions of the
CPU and makes cryptographic operations much faster. On x64 and x86 this requires [NASM](https://www.nasm.us), which is
downloaded while configuring (the same package and SHA512 as used by [vcpkg](https://github.com/microsoft/vcpkg)), unless
`NASM_COMMAND` is set. On arm64 it requires `clang-cl`, from the "C++ Clang Compiler for Windows" component of Visual
Studio or from [LLVM](https://llvm.org) (installed on the GitHub arm64 runners), because OpenSSL only has arm64 assembly
code for Windows in its `VC-WIN64-CLANGASM-ARM` target, which compiles with MSVC and assembles with `clang-cl`.
Set `OPENSSL_NO_ASM` to `ON` to build without assembly code.

Archives of earlier releases (OpenSSL 1.x) were built by hand and are named with the bitness (`64` or `32`) instead of
the architecture, for example `OpenSSL_1_1_1g-install-msvc1900-64.tar.gz`.

## Build locally

To try a new OpenSSL version or investigate a build error, the archives can be built the same way as by the workflow.
Requirements: Visual Studio, CMake 3.25 or later and a native Windows Perl, such as [Strawberry Perl](https://strawberryperl.com/)
(the Perl distributed with Git for Windows does not work). NASM is downloaded automatically for x64 and x86; arm64 requires `clang-cl` (see above).

```
cmake -S . -B build -A ARM64 -DOPENSSL_VERSION=3.5.10 -DPERL_COMMAND=C:/Strawberry/perl/bin/perl.exe
cmake --build build --config Release
```

Use `-A x64` for x64. No Visual Studio command prompt is needed: while configuring, CMake gets the environment (`PATH`,
`INCLUDE`, `LIB`, `LIBPATH`) from `vcvarsall.bat` of the Visual Studio instance and architecture it selected, and runs
Perl and `nmake` with it. The combined archive is created in the `build` folder, the Release and Debug archives in its
`OpenSSL-Release` and `OpenSSL-Debug` subfolders.

## Test an OpenSSL install tree

[scripts/test-openssl.cmake](scripts/test-openssl.cmake) tests an install tree or an archive containing one: it checks the
architecture of the DLLs, that `LICENSE.txt`, `BUILD_INFO.txt` and `openssl.spdx.json` are included and that the SBOM
lists all files of the install tree with their correct checksums (on Windows), then builds the
[test project](test/CMakeLists.txt) against it in the Release and Debug configurations and runs it. The test project finds OpenSSL with `find_package(OpenSSL)`, as Slicer does, and
checks the version, a SHA-256 digest and the creation of a TLS context. It works on all platforms.

```
cmake -DOPENSSL_ROOT_DIR=C:/path/OpenSSL_3_5_10-install-msvc1944-x64/Release -DARCH=x64 -DVERSION=3.5.10 -DWORK_DIR=C:/t/test -P scripts/test-openssl.cmake
cmake -DARCHIVE=C:/path/OpenSSL_3_5_10-install-msvc1944-x64-Release.tar.gz -DARCH=x64 -DWORK_DIR=C:/t/test -P scripts/test-openssl.cmake
cmake -DOPENSSL_ROOT_DIR=/usr/local/openssl -DWORK_DIR=/tmp/test -P scripts/test-openssl.cmake
```

## Alternative considered: CPython's OpenSSL builds

Instead of building OpenSSL, the Windows packages could also be made from the OpenSSL builds that CPython uses on
Windows, published by the CPython project in [python/cpython-bin-deps](https://github.com/python/cpython-bin-deps)
(one `openssl-bin-<version>` tag per OpenSSL version, with `amd64` and `arm64` folders). This was tried and works:
repackaging takes less than a minute, the DLLs are signed by the Python Software Foundation, and they passed the test
above for x64 and arm64. Differences: only Release builds are available (they work in Debug builds too, since OpenSSL
has a C interface), and the x64 DLLs are named `libcrypto-3.dll` and `libssl-3.dll` (without `-x64`).

It was not used, for consistency with the other platforms, where Slicer builds OpenSSL from source: the same OpenSSL
version, build options and process are used everywhere, and Slicer does not depend on another project's release
schedule.

## License

This project is covered by the OSI-approved BSD 3-clause License.

OpenSSL is distributed under the [OpenSSL License][openssl-license]. For more information about OpenSSL, visit https://www.openssl.org/

[openssl-license]: https://www.openssl.org/source/license.html
