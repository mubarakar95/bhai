#!/usr/bin/env bash
# Checks that the iPhone app contains no way to pay for Premium other than Apple's, not even
# unused code. Apple rejected the app for that (guideline 2.5.19), so run this before every
# upload to App Store Connect. CI runs it too.
#
#   tool/check_iphone_app.sh                      compiles the app as for the App Store (any computer)
#   tool/check_iphone_app.sh path/to/Runner.app   checks a finished app (Mac)
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

if [ $# -gt 0 ]; then
  target=$1
  [ -e "$target/Frameworks/App.framework/App" ] || { echo "Not an iPhone app: $target"; exit 2; }
else
  cache="$(dirname "$(readlink -f "$(command -v flutter)")")/cache"
  target=$(mktemp -d)
  trap 'rm -rf "$target"' EXIT
  "$cache/dart-sdk/bin/dartaotruntime" "$cache/dart-sdk/bin/snapshots/frontend_server_aot.dart.snapshot" \
    --sdk-root "$cache/artifacts/engine/common/flutter_patched_sdk_product/" --target=flutter \
    -Ddart.vm.profile=false -Ddart.vm.product=true --aot --tfa --target-os ios \
    --packages .dart_tool/package_config.json --output-dill "$target/app.dill" \
    package:room_rental/main.dart > /dev/null
  cp ios/Runner/Info.plist "$target/"
fi

# Without this, a wrong path or a failed build would look like a clean app.
grep -raqF 'apple-purchase' "$target" || { echo "Apple payment is missing, so this is not the right app."; exit 2; }

found=0
for word in 9656399452 'WhatsApp opens' 'Buy on WhatsApp' 'Premium plan request' \
  'upi://' phonepe PhonePe paytm Paytm GPay YouPi razorpay cashfree; do
  if grep -raqF "$word" "$target"; then echo "Found in the iPhone app: $word"; found=1; fi
done
[ $found -eq 0 ] && echo 'The iPhone app has no outside payment.'
exit $found
