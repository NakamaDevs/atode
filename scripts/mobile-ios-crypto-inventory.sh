#!/bin/sh
# Print the crypto inventory of an iOS archive of the mobile app (#21):
# each binary, its libraries, the crypto and network symbols it imports,
# and the marks of a TLS library in the Flutter engine. The export
# compliance record (docs/mobile-export-compliance.md) uses the output.
#
#   mobile-ios-crypto-inventory.sh <path to .xcarchive>
#
# It reads files only. A binary of a release build has no local symbol
# names, so a count of zero defined symbols proves nothing. The imported
# symbols are always there, because the loader needs them. The dSYM of the
# archive has the names of the local symbols.
set -eu
archive=${1:?usage: mobile-ios-crypto-inventory.sh <path to .xcarchive>}
app=$archive/Products/Applications/Runner.app
if [ ! -d "$app" ]; then
  echo "mobile-ios-crypto-inventory.sh: $archive has no Runner.app." >&2
  exit 1
fi
plist() {
  /usr/libexec/PlistBuddy -c "Print $1" "$app/Info.plist" 2>/dev/null || echo "(not set)"
}
echo "App: $(plist CFBundleIdentifier) $(plist CFBundleShortVersionString) ($(plist CFBundleVersion))"
echo "ITSAppUsesNonExemptEncryption: $(plist ITSAppUsesNonExemptEncryption)"
# A signed app: its identifier, team, and signing authorities. An app with
# no signature: the message of codesign.
signature=$(codesign -dvv "$app" 2>&1 || true)
if echo "$signature" | grep -q '^TeamIdentifier='; then
  echo "Signature:"
  echo "$signature" | grep -E '^(Identifier|TeamIdentifier|Authority)=' | sed 's/^/  /'
else
  echo "Signature: $(echo "$signature" | head -1 | sed 's/^.*: //')"
fi

imports='from (CryptoKit|Security|LocalAuthentication|Network|CFNetwork)\)|_CC_|_CCCrypt|_CCHmac|_SSL[A-Z]|_nw_|NSURLSession'
# Each framework of the app, so a new one cannot stay out of the list.
binaries=Runner
for framework in "$app"/Frameworks/*.framework; do
  name=$(basename "$framework" .framework)
  binaries="$binaries Frameworks/$name.framework/$name"
done
for binary in $binaries PlugIns/ShareExtension.appex/ShareExtension; do
  path=$app/$binary
  [ -f "$path" ] || continue
  echo
  echo "== $binary"
  echo "architectures: $(lipo -archs "$path")"
  echo "sha256: $(shasum -a 256 "$path" | cut -d' ' -f1)"
  echo "defined external symbols: $(nm -gU "$path" 2>/dev/null | wc -l | tr -d ' ')"
  echo "libraries that are not in /usr/lib/swift:"
  otool -L "$path" | tail -n +2 | awk '{print $1}' | grep -v '^/usr/lib/swift/' | sed 's/^/  /'
  echo "imported crypto and network symbols:"
  nm -um "$path" 2>/dev/null | grep -E "$imports" |
    sed -E 's/^ *\(undefined\) (weak )?external //' | sed 's/^/  /' || true
done

engine=$app/Frameworks/Flutter.framework/Flutter
echo
echo "== TLS library in the Flutter engine"
echo "strings with a BoringSSL source path: $(strings -a "$engine" | grep -c 'third_party/boringssl/src/' || true)"
echo "strings that name a TLS cipher suite: $(strings -a "$engine" | grep -c -E '^(TLS_|ECDHE-)' || true)"
symbols=$archive/dSYMs/Flutter.framework.dSYM/Contents/Resources/DWARF/Flutter
if [ -f "$symbols" ]; then
  echo "engine UUID: $(dwarfdump --uuid "$engine" | awk '{print $2}')"
  echo "dSYM UUID:   $(dwarfdump --uuid "$symbols" | awk '{print $2}')"
  echo "TLS and cipher functions in the dSYM:"
  nm "$symbols" 2>/dev/null |
    grep -E ' [tT] _(SSL_do_handshake|SSL_read|SSL_write|EVP_aead_aes_128_gcm|EVP_aead_aes_256_gcm|EVP_aead_chacha20_poly1305|X25519|aes_hw_encrypt|CRYPTO_chacha_20)$' |
    awk '{print "  " $3 " at " $1}'
else
  echo "no dSYM for the engine: the names of its local symbols are not available."
fi

snapshot=$app/Frameworks/App.framework/App
echo
echo "== Dart code in the app snapshot (strings)"
for mark in 'package:serverpod_client/src/serverpod_client_io.dart' _SecureFilterImpl \
  'package:crypto/src/sha256.dart' 'package:flutter_secure_storage' \
  pointycastle 'package:encrypt' 'package:cryptography' \
  'package:cupertino_http/src/cupertino_client.dart' \
  'package:atode_client/src/transport_client.dart'; do
  echo "$mark: $(strings -a "$snapshot" | grep -c -F "$mark" || true)"
done
