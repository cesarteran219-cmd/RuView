# RuView for iPhone

A native SwiftUI companion for [RuView](https://github.com/ruvnet/RuView).
Requires **iOS 16 or later**. This app is intended for personal sideloading.

## What is included

- Presence, estimated occupancy, motion state, sensor nodes, and received signal readings from a RuView sensing server.
- Experimental breathing and heart-rate estimates when the server supplies them. Missing values remain unavailable.
- Session charts for received signal strength and motion energy.
- Server connection settings with per-server API tokens stored in the iPhone Keychain.
- An explicitly selected offline demo. The app never substitutes demo readings for a failed live feed.
- Reconnection and stale-frame handling. A lost feed clears current readings.

The iPhone is a **client**, not a Wi-Fi CSI sensor. It does not see through walls
or measure a room by itself. Live input requires a compatible RuView server and
supported sensing hardware. The project is experimental; readings are not
medical measurements or a safety system. This app does not claim validated
pose tracking and does not fabricate a floor plan or body skeleton.

## Get and sideload the IPA

1. Open the **RuView iPhone IPA** workflow in this repository's Actions tab.
2. Download the `RuView-unsigned-IPA` artifact from a successful build and unzip it.
3. Import `RuView-unsigned.ipa` into your sideloading tool and sign it using your own Apple account or development certificate.
4. Follow your signing tool's installation instructions. If iOS asks for Developer Mode, enable it in **Settings > Privacy & Security > Developer Mode** and restart as prompted.

**Signing status:** this is a real, compiled iPhoneOS arm64 app packaged as an
IPA. It has no Apple provisioning profile. Downloading it to Files or tapping
the file alone does not install it. A sideloading tool must sign and provision
it for your device. The build does not request or store Apple credentials.

Common desktop-assisted options are [Sideloadly](https://sideloadly.io/) and
[AltStore Classic](https://faq.altstore.io/). Use an already configured
signing app if you have one on your iPhone. Certificate duration and renewal
depend on your Apple account and signing method.

## First launch

Choose **Explore the demo** to try the interface immediately without any server.
The amber `DEMO · SIMULATED DATA` banner stays visible in the demo dashboard and
charts. Server-generated simulation is separately labeled.

For a real server:

1. Connect the iPhone and RuView server to the same Wi-Fi network.
2. Open **Setup** and enter the server's HTTP base URL, such as `http://192.168.1.25:3000`.
3. Enter its `RUVIEW_API_TOKEN`. Use the sensing server's HTTP port; the same listener supports `/ws/sensing`.
4. Tap **Save & connect** and allow **Local Network** access when iOS asks.

Do not use `localhost` or `127.0.0.1` for a server on your Mac; on the phone
those addresses refer to the phone itself. A remote server should use HTTPS
with a valid certificate. The app rejects redirects so a credential is never
silently forwarded to a different server.

### Run a server with simulated input on your Mac or PC

With Docker installed, run the commands below in the server computer's terminal.
Replace the example IP with that computer's LAN IP. This starts an evaluation
server with **synthetic input**, not hardware sensing.

```bash
export RUVIEW_PHONE_HOST=192.168.1.25
export RUVIEW_API_TOKEN="$(openssl rand -hex 32)"
docker run --rm --name ruview-phone \
  -p "$RUVIEW_PHONE_HOST:3000:3000" \
  -e RUVIEW_API_TOKEN \
  -e CSI_SOURCE=simulated \
  -e SENSING_ALLOWED_HOSTS="$RUVIEW_PHONE_HOST,localhost,127.0.0.1" \
  ruvnet/wifi-densepose:latest
```

Enter `http://192.168.1.25:3000` (using your actual IP) and the generated token
in the app. Keep the server terminal running. Use your shell or password
manager to transfer your token; never commit it to this repository.

For ESP32 hardware, use the upstream [user guide](../../docs/user-guide.md)
and configure `CSI_SOURCE=esp32`, UDP ingestion, and a source allowlist for
your actual nodes. This iPhone app does not flash firmware or expose your
server to the public internet.

### If the app cannot connect

- **HTTP 401/403:** check the API token.
- **HTTP 421:** add the exact hostname or IP used by the phone to `SENSING_ALLOWED_HOSTS` on the server.
- **Connection refused:** check that the server runs on the supplied port, accepts LAN connections, and that the host firewall permits the connection.
- **Local Network denied:** enable RuView's Local Network permission in iOS Settings.
- **Stale data:** check the sensors, server clock, and data feed. The app intentionally removes expired readings.
- **Public HTTP URL:** use HTTPS; the app permits cleartext HTTP only for local hostnames/private or link-local addresses through Apple's ATS configuration.

## Build locally or on GitHub

The dedicated `iphone-app` branch contains this client. The Xcode project is
generated from `project.yml`; no Expo, React Native, CocoaPods, or paid build
service is required.

On a Mac with Xcode, Python 3, and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
git clone --branch iphone-app https://github.com/cesarteran219-cmd/RuView.git
cd RuView/ui/iphone
bash test-ios.sh
bash build-ipa.sh
```

The GitHub workflow uses a macOS runner, runs focused iOS simulator tests,
then compiles the physical-device target. `build-ipa.sh` verifies the Mach-O
platform is iPhoneOS (not Simulator), arm64 architecture, package structure,
and executable permissions before creating:

```text
dist/RuView-unsigned.ipa
dist/RuView-unsigned.ipa.sha256
```

If simulator capture is available, the artifact also includes a real
`RuView-preview.png` screenshot. Passing simulator tests and compilation
do not constitute validation against physical RuView sensors or a sideloaded
physical iPhone.

## Data and privacy

The app communicates only with the server you choose. It does not upload data
to an analytics service. API tokens are scoped to the canonical server URL in
Keychain; changing the address clears the token field to avoid accidental
credential reuse. Session charts live in memory. The connection pauses when
the app enters the background. `Forget this server` removes the selected
server and its saved token.

## Attribution

Based on the RuView wire protocol and documentation from
[ruvnet/RuView](https://github.com/ruvnet/RuView). The upstream MIT license is
retained in the repository root. This is an independent companion application.
