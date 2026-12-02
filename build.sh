#!/usr/bin/env bash
# Builds Rex Links into ~/Applications/Rex Links.app and registers it with Launch Services.
#   bash build.sh                 build and register
#   bash build.sh --set-default   also make it the default browser; the browser that was the
#                                 default keeps getting every link that isn't for Rex
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/Rex Links.app"
BUNDLE_ID="com.cirdes.rex-links"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# A fixed self-signed certificate in the login keychain, one per machine. With an ad-hoc
# signature every build changes the app's hash and macOS forgets its Accessibility permission;
# signed with the same certificate, the permission survives rebuilds.
IDENTITY="Rex Links Local"

ensure_identity() {
  security find-certificate -c "$IDENTITY" >/dev/null 2>&1 && return
  local tmp; tmp="$(mktemp -d)"
  cat >"$tmp/cfg" <<CFG
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $IDENTITY
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CFG
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$tmp/cfg" \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
  # The password only carries the .p12 into the keychain; the file is deleted right after.
  /usr/bin/openssl pkcs12 -export -name "$IDENTITY" -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
    -out "$tmp/id.p12" -passout pass:rex-links
  security import "$tmp/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P rex-links -T /usr/bin/codesign >/dev/null
  rm -rf "$tmp"
  echo "created certificate '$IDENTITY'"
}

mkdir -p "$APP/Contents/MacOS"
cp "$DIR/Info.plist" "$APP/Contents/Info.plist"
swiftc -O "$DIR/main.swift" -o "$APP/Contents/MacOS/RexLinks"
ensure_identity
# The first signature right after creating the certificate can fail; one retry is enough.
codesign --force --sign "$IDENTITY" "$APP" >/dev/null 2>&1 || codesign --force --sign "$IDENTITY" "$APP" >/dev/null
"$LSREGISTER" -f "$APP"
echo "ok: $APP"

if [ "${1:-}" = "--set-default" ]; then
  swift - "$APP" "$BUNDLE_ID" <<'SWIFT'
import Cocoa
let app = URL(fileURLWithPath: CommandLine.arguments[1])
let me = CommandLine.arguments[2]
let ws = NSWorkspace.shared

// Remember the current browser, unless it's already us.
if let current = ws.urlForApplication(toOpen: URL(string: "https://example.com")!),
   let id = Bundle(url: current)?.bundleIdentifier, id != me {
  UserDefaults(suiteName: me)?.set(id, forKey: "browser")
  print("links outside Rex go to:", id)
}

let group = DispatchGroup()
for scheme in ["http", "https"] {
  group.enter()
  ws.setDefaultApplication(at: app, toOpenURLsWithScheme: scheme) { err in
    print(scheme, err.map { "error: \($0.localizedDescription)" } ?? "ok")
    group.leave()
  }
}
group.notify(queue: .main) { exit(0) }
RunLoop.main.run()
SWIFT
fi
