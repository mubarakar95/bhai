import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/app_style.dart';
import '../core/constants/colors.dart';
import '../core/models/subscription_plan.dart';
import '../core/providers/app_providers.dart';
import '../core/services/app_update_service.dart';
import '../core/services/apple_purchases.dart';
import '../core/services/supabase_service.dart';
import '../core/utils/iphone_app.dart';
import '../core/widgets/fraud_warning.dart';
import '../core/widgets/free_plan_reminder.dart';
import '../core/widgets/online_storage_bar.dart';
import 'dashboard/presentation/dashboard_screen.dart';
import 'guests/presentation/guests_screen.dart';
import 'properties/presentation/properties_screen.dart';
import 'settings/presentation/settings_screen.dart';
import '../core/l10n/app_language.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({Key? key}) : super(key: key);

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  final List<Widget> _screens = const [
    DashboardScreen(),
    GuestsScreen(),
    PropertiesScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Defer non-critical cloud version check slightly so app startup and touch responses are silky smooth
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) AppUpdateService().requireLatestVersion(context);
      });
      if (isIPhoneApp) ref.read(applePurchasesProvider).start();
      _runDailyAccounts();
      _tellPlanIsEnding().then((_) => _warnAboutGuestsAddedOffline());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Many owners never close the app, so a new version is also looked for here.
    if (state == AppLifecycleState.resumed && mounted) {
      AppUpdateService().requireLatestVersion(context);
      // The owner's plan may have been switched on in the meantime.
      ref.read(authProvider.notifier).refreshOwner();
      if (isIPhoneApp) ref.read(applePurchasesProvider).settleUnfinished();
      _warnAboutGuestsAddedOffline();
    }
  }

  /// Says at every start, in the last 30 days of a plan, that online saving will stop.
  Future<void> _tellPlanIsEnding() async {
    final owner = ref.read(authProvider).value;
    if (owner == null || SubscriptionPlanConfig.daysUntilPlanEnds(owner) == null) return;
    await showPlanNotice(
      Navigator.of(context),
      icon: Icons.schedule_rounded,
      title: tr('Online saving will stop on {0}',
          [trDate('dd MMM yyyy', owner.planExpiresAt!.toLocal())]),
      message: tr(
          'After that day the app is free to use, but your records are saved only on this phone. Choose a Premium plan to keep saving online.'),
    );
  }

  bool _checkingGuests = false;

  /// Guests added without internet are checked against other owners' reports later.
  Future<void> _warnAboutGuestsAddedOffline() async {
    if (_checkingGuests) return;
    _checkingGuests = true;
    try {
      final db = SupabaseService.instance;
      for (final (:guest, :report) in await db.findReportedAmongUncheckedGuests()) {
        if (!mounted) return;
        await showFraudWarning(context, db, report, aadhaar: guest.aadhaarNo, addedGuest: guest);
      }
    } finally {
      _checkingGuests = false;
    }
  }

  /// First open of the day: recalculate everybody's balances from fresh data.
  Future<void> _runDailyAccounts() async {
    final ran = await SupabaseService.instance.runDailyCalculationIfNeeded();
    if (!ran || !mounted) return;
    await ref.read(staysProvider.notifier).loadStays();
    ref.invalidate(billingSummaryProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr("Today's accounts have been calculated.")),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(homeNavIndexProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Container(
        decoration: AppColors.backgroundGradient,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: _screens[currentIndex],
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OnlineStorageBar(),
              if (isYouthStyle)
                _buildYouthMenu(currentIndex)
              else
              SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AppColors.glassBorder, width: 1.2),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 20,
                    spreadRadius: 0,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _buildNavItem(0, Icons.home_rounded, tr('Home'), currentIndex),
                  _buildNavItem(1, Icons.people_alt_rounded, tr('Guests'), currentIndex),
                  _buildNavItem(2, Icons.business_rounded, tr('Properties'), currentIndex),
                  _buildNavItem(3, Icons.tune_rounded, tr('Settings'), currentIndex),
                ],
              ),
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }

  /// Flat, regular-height menu of the youth style.
  Widget _buildYouthMenu(int currentIndex) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.glassBorder)),
      ),
      child: NavigationBar(
        height: 60,
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.primary.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 13.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? AppColors.primary : AppColors.textSecondary,
          );
        }),
        selectedIndex: currentIndex,
        onDestinationSelected: (index) => ref.read(homeNavIndexProvider.notifier).state = index,
        destinations: [
          for (final (icon, label) in [
            (Icons.home_rounded, tr('Home')),
            (Icons.people_alt_rounded, tr('Guests')),
            (Icons.business_rounded, tr('Properties')),
            (Icons.tune_rounded, tr('Settings')),
          ])
            NavigationDestination(
              icon: Icon(icon, size: 23, color: AppColors.textSecondary),
              selectedIcon: Icon(icon, size: 23, color: AppColors.primary),
              label: label,
            ),
        ],
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label, int currentIndex) {
    final bool isSelected = currentIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => ref.read(homeNavIndexProvider.notifier).state = index,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primaryPill.withOpacity(0.14) : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  size: 28,
                  color: isSelected ? AppColors.primaryPill : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: isSelected ? AppColors.primaryPill : AppColors.textSecondary,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
