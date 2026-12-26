import 'package:flutter/foundation.dart';

/// Whether this is the iPhone app.
///
/// In store builds the compiler already knows the answer, so code behind `if (!isIPhoneApp)` is
/// left out of the iPhone app completely, along with its texts. That matters for paying on
/// WhatsApp: Apple rejects an app that contains another way to pay, even one nobody can open.
/// `tool/check_iphone_app.sh` checks the finished app.
@pragma('vm:platform-const-if', !kDebugMode)
bool get isIPhoneApp => defaultTargetPlatform == TargetPlatform.iOS;
