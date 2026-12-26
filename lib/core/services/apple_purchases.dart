import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/app_providers.dart';

/// The plans as they are named in App Store Connect, with the plan ids the app uses. The same
/// list is in supabase/functions/apple-purchase.
const applePlanIds = {
  'com.mubaraktech.bhaiapp.premium.1year': 'plan_699',
  'com.mubaraktech.bhaiapp.premium.2years': 'plan_1299',
  'com.mubaraktech.bhaiapp.premium.3years': 'plan_1899',
};

/// What to tell the owner after buying or restoring.
enum PurchaseNotice {
  /// Premium is on.
  on,

  /// Somebody else, such as a parent, has to approve the payment first.
  waiting,

  /// Apple took the payment, but our server could not be asked yet. Tried again later.
  notStartedYet,

  /// Our server does not accept the purchase.
  refused,

  /// The payment did not go through.
  failed,

  /// Bought for another Bhai App account, which has the Premium now.
  otherAccount,

  /// There is nothing to restore.
  nothingFound,
}

/// A purchase as Apple knows it. [signed] is Apple's own proof of it.
typedef AppleTransaction = ({int id, String signed});

/// Apple's payment system, apart from [ApplePurchases] so that can be tested.
class AppleStore {
  AppleStore() {
    InAppPurchaseStoreKitPlatform.registerPlatform();
  }

  InAppPurchasePlatform get _store => InAppPurchasePlatform.instance;

  Stream<List<PurchaseDetails>> get purchases => _store.purchaseStream;

  /// The plans on sale, the shortest first. Prices are in the money of the owner's App Store.
  Future<List<ProductDetails>> plans() async {
    final found = (await _store.queryProductDetails(applePlanIds.keys.toSet())).productDetails;
    return [
      for (final id in applePlanIds.keys) ...found.where((p) => p.id == id),
    ];
  }

  /// [ownerId] goes into Apple's proof, so the plan can only go to that account.
  Future<void> buy(ProductDetails plan, String ownerId) => _store.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: plan, applicationUserName: ownerId));

  /// Paid, but not yet passed on to our server.
  Future<List<AppleTransaction>> unfinished() async =>
      _signed(await SK2Transaction.unfinishedTransactions());

  /// Everything this Apple Account has bought in the app.
  Future<List<AppleTransaction>> bought() async =>
      _signed(await SK2Transaction.currentEntitlements());

  /// Asks Apple for purchases made on another phone. The owner may have to sign in.
  Future<void> sync() => InAppPurchaseStoreKitPlatformAddition().sync();

  /// Tells Apple that the owner has what they paid for.
  Future<void> finish(int id) => SK2Transaction.finish(id);

  static List<AppleTransaction> _signed(List<SK2Transaction> all) => [
        for (final t in all)
          if (t.receiptData != null) (id: int.parse(t.id), signed: t.receiptData!),
      ];
}

/// Buys Premium on an iPhone. Apple takes the payment, and our server checks Apple's proof and
/// switches the plan on. A payment stays "unfinished" with Apple until the server has done so,
/// so none is lost when the internet or the app stops in between.
class ApplePurchases {
  ApplePurchases({required this.store, required this.confirm, required this.onPlanChanged});

  final AppleStore store;

  /// Gives Apple's proof to our server. Returns `on`, `ended`, `refunded` or `other_account`.
  final Future<String> Function(String signed) confirm;

  final Future<void> Function() onPlanChanged;

  StreamSubscription<List<PurchaseDetails>>? _purchases;
  ({String planId, Completer<PurchaseNotice?> done})? _buying;

  /// Call when the owner is signed in, before anything is bought.
  Future<void> start() async {
    _purchases ??= store.purchases.listen((all) => all.forEach(_onPurchase));
    await settleUnfinished();
  }

  void dispose() => _purchases?.cancel();

  /// Passes on payments the server has not heard of yet. Returns what the owner should know
  /// about the last one, or null when there are none.
  Future<PurchaseNotice?> settleUnfinished() async {
    try {
      return await _settleAll(await store.unfinished());
    } on PlatformException catch (e) {
      debugPrint('Unfinished purchases unknown: $e');
      return null;
    }
  }

  /// Null when the owner closed Apple's payment screen.
  Future<PurchaseNotice?> buy(ProductDetails plan, String ownerId) async {
    // Never take a second payment while the first one has not started a plan.
    final earlier = await settleUnfinished();
    if (earlier != null && earlier != PurchaseNotice.otherAccount) return earlier;

    final done = Completer<PurchaseNotice?>();
    _buying = (planId: plan.id, done: done);
    try {
      await store.buy(plan, ownerId);
      return await done.future;
    } on PlatformException catch (e) {
      debugPrint('Apple purchase: $e');
      return PurchaseNotice.failed;
    } finally {
      _buying = null;
    }
  }

  Future<PurchaseNotice> restore() async {
    try {
      var found = {...await store.unfinished(), ...await store.bought()};
      if (found.isEmpty) {
        await store.sync();
        found = {...await store.unfinished(), ...await store.bought()};
      }
      return await _settleAll(found) ?? PurchaseNotice.nothingFound;
    } on PlatformException catch (e) {
      debugPrint('Apple restore: $e');
      return PurchaseNotice.nothingFound;
    }
  }

  Future<void> _onPurchase(PurchaseDetails purchase) async {
    final notice = switch (purchase.status) {
      PurchaseStatus.pending => PurchaseNotice.waiting,
      PurchaseStatus.canceled => null,
      PurchaseStatus.error => PurchaseNotice.failed,
      PurchaseStatus.purchased || PurchaseStatus.restored => await _settle((
          id: int.parse(purchase.purchaseID!),
          signed: purchase.verificationData.serverVerificationData,
        )),
    };
    final buying = _buying;
    if (buying != null && buying.planId == purchase.productID && !buying.done.isCompleted) {
      buying.done.complete(notice);
    }
  }

  /// The most useful notice wins: a plan that is on, then a problem, then the rest.
  Future<PurchaseNotice?> _settleAll(Iterable<AppleTransaction> all) async {
    PurchaseNotice? result;
    for (final transaction in all) {
      final notice = await _settle(transaction);
      if (notice != null && (result == null || notice.index < result.index)) result = notice;
    }
    return result;
  }

  Future<PurchaseNotice?> _settle(AppleTransaction transaction) async {
    final String answer;
    try {
      answer = await confirm(transaction.signed);
    } on FunctionException catch (e) {
      debugPrint('Apple purchase not accepted: ${e.status} ${e.details}');
      return e.status == 422 ? PurchaseNotice.refused : PurchaseNotice.notStartedYet;
    } catch (e) {
      debugPrint('Apple purchase not passed on: $e');
      return PurchaseNotice.notStartedYet;
    }
    try {
      await store.finish(transaction.id);
    } on PlatformException catch (e) {
      debugPrint('Purchase not finished: $e'); // Finished the next time instead.
    }
    if (answer == 'other_account') return PurchaseNotice.otherAccount;
    if (answer != 'on') return null;
    await onPlanChanged();
    return PurchaseNotice.on;
  }
}

/// Read only behind `if (isIPhoneApp)`.
final applePurchasesProvider = Provider<ApplePurchases>((ref) {
  final purchases = ApplePurchases(
    store: AppleStore(),
    confirm: (signed) async {
      final response = await Supabase.instance.client.functions
          .invoke('apple-purchase', body: {'transaction': signed})
          .timeout(const Duration(seconds: 30));
      return (response.data as Map)['result'] as String;
    },
    onPlanChanged: () => ref.read(authProvider.notifier).refreshOwner(),
  );
  ref.onDispose(purchases.dispose);
  return purchases;
});
