#!/usr/bin/env bash
# Build a real iPhoneOS executable. The resulting IPA must be signed by the
# user's sideloading tool before installation on a physical iPhone.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf '%s\n' 'This build requires macOS with full Xcode. Use the RuView iPhone IPA GitHub workflow.' >&2
  exit 1
fi
if [[ "$#" -gt 1 ]]; then
  printf '%s\n' 'Usage: bash build-ipa.sh [output-directory]' >&2
  exit 2
fi
for ruview_tool in xcodegen xcodebuild xcrun python3 zip shasum; do
  if ! command -v "$ruview_tool" >/dev/null 2>&1; then
    printf 'Missing build tool: %s\n' "$ruview_tool" >&2
    exit 1
  fi
done

ruview_source_dir="$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ruview_output_dir="${1:-$ruview_source_dir/dist}"
mkdir -p -- "$ruview_output_dir"
ruview_output_dir="$(cd -- "$ruview_output_dir" && pwd -P)"
ruview_build_dir="$(mktemp -d "${TMPDIR:-/tmp}/ruview-iphone.XXXXXX")"
trap 'rm -rf -- "$ruview_build_dir"' EXIT

xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
cd -- "$ruview_source_dir"
xcodegen generate --spec project.yml

xcodebuild \
  -project RuView.xcodeproj \
  -scheme RuView \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$ruview_build_dir/DerivedData" \
  -quiet \
  build \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  SUPPORTED_PLATFORMS=iphoneos \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY= \
  DEVELOPMENT_TEAM= \
  PROVISIONING_PROFILE_SPECIFIER=

ruview_app="$ruview_build_dir/DerivedData/Build/Products/Release-iphoneos/RuView.app"
python3 - "$ruview_app" <<'PY'
import pathlib
import plistlib
import struct
import sys

app = pathlib.Path(sys.argv[1])
with (app / "Info.plist").open("rb") as stream:
    info = plistlib.load(stream)
if info.get("CFBundlePackageType") != "APPL":
    raise SystemExit("Build did not produce an application bundle")
if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
    raise SystemExit("Refusing to package a non-iPhoneOS app")
executable_name = info.get("CFBundleExecutable", "")
if not executable_name or pathlib.Path(executable_name).name != executable_name:
    raise SystemExit("Invalid application executable name")
executable = app / executable_name
data = executable.read_bytes()
if len(data) < 32:
    raise SystemExit("Application executable is empty or invalid")
magic, cpu_type, _, file_type, command_count, command_bytes, _, _ = struct.unpack_from("<IiiIIIII", data)
if magic != 0xFEEDFACF or cpu_type != 0x0100000C or file_type != 2:
    raise SystemExit("Expected a thin arm64 Mach-O executable")
if 32 + command_bytes > len(data):
    raise SystemExit("Malformed Mach-O load commands")
offset = 32
platforms = []
for _ in range(command_count):
    if offset + 8 > 32 + command_bytes:
        raise SystemExit("Truncated Mach-O load command")
    command, size = struct.unpack_from("<II", data, offset)
    if size < 8 or offset + size > 32 + command_bytes:
        raise SystemExit("Invalid Mach-O load-command size")
    if command == 0x32:  # LC_BUILD_VERSION
        if size < 24:
            raise SystemExit("Invalid LC_BUILD_VERSION")
        platforms.append(struct.unpack_from("<I", data, offset + 8)[0])
    offset += size
if platforms != [2]:  # PLATFORM_IOS. PLATFORM_IOSSIMULATOR is 7.
    raise SystemExit(f"Refusing a simulator or unknown platform executable: {platforms}")
if (app / "embedded.mobileprovision").exists():
    raise SystemExit("Unsigned build unexpectedly contains a provisioning profile")
print(f"Verified iPhoneOS arm64 executable: {info['CFBundleIdentifier']} {info['CFBundleShortVersionString']}")
print("Signing status: no Apple provisioning profile; sign with your sideloading tool.")
PY

mkdir -p "$ruview_build_dir/package/Payload"
cp -R "$ruview_app" "$ruview_build_dir/package/Payload/RuView.app"
(
  cd -- "$ruview_build_dir/package"
  zip -qry "$ruview_build_dir/RuView-unsigned.ipa" Payload
)
python3 - "$ruview_build_dir/RuView-unsigned.ipa" <<'PY'
import sys
import zipfile

with zipfile.ZipFile(sys.argv[1]) as archive:
    if archive.testzip() is not None:
        raise SystemExit("IPA archive failed integrity verification")
    required = {"Payload/RuView.app/Info.plist", "Payload/RuView.app/RuView"}
    if not required.issubset(archive.namelist()):
        raise SystemExit("IPA is missing the compiled app or Info.plist")
    executable = archive.getinfo("Payload/RuView.app/RuView")
    if not (executable.external_attr >> 16) & 0o111:
        raise SystemExit("IPA did not preserve executable permissions")
print("Verified IPA layout, ZIP integrity, and executable permissions.")
PY
mv -f -- "$ruview_build_dir/RuView-unsigned.ipa" "$ruview_output_dir/RuView-unsigned.ipa"
(
  cd -- "$ruview_output_dir"
  shasum -a 256 RuView-unsigned.ipa > RuView-unsigned.ipa.sha256
)
printf 'IPA: %s/RuView-unsigned.ipa\n' "$ruview_output_dir"
printf 'SHA-256: %s/RuView-unsigned.ipa.sha256\n' "$ruview_output_dir"
