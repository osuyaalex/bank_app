import 'package:banking_app/firebase%20network/daily_resets.dart';
import 'package:banking_app/login%20pages/passwordless_signup.dart';
import 'package:banking_app/login%20pages/sign_in_page.dart';
import 'package:banking_app/main_page/home_page.dart';
import 'package:banking_app/providers/progressba_provider.dart';
import 'package:banking_app/root_page.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:workmanager/workmanager.dart';
import 'firebase network/sms_service.dart';
import 'firebase_notifications.dart';
import 'data/onboarding_gate.dart';
import 'data/pending_notifications.dart';
import 'data/spend_repository.dart';
import 'firebase_options.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'main_page/sort_flow_page.dart';
import 'main_page/how_it_works_page.dart';
import 'main_page/select_track_items.dart';
import 'main_page/pending_page.dart';
import 'main_page/preparing_page.dart';
import 'main_page/summary.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  String currentMonth = DateFormat('MMMM yyyy').format(DateTime.now());
  currentMonth = currentMonth.replaceAll(' ', '');
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Your daily spend reset logic
    if (task == "resetDailySpendTask"){
      await DailyResets().resetDailySpend(currentMonth);
     // await DailyResets().clearDailyMessageIds();
    }else if(task == "trackDailySpend"){
      SmsService().getSmsMessages();
    }else if(task == "dailyDigestTask"){
      // Computed when it fires, not when it was scheduled, so the figures are
      // the day's own rather than yesterday's.
      try {
        await PendingNotifications.ensureInitialized();
        final repo = SpendRepository();
        final digest = await repo.dailyDigest();
        await PendingNotifications.showDigest(
          spent: digest.spent,
          budget: digest.budget,
          pending: digest.pending,
          unsorted: digest.unsorted,
          currency: await repo.currencySymbol(),
        );
      } catch (e) {
        print('Daily digest failed: $e');
      }
    }
    return Future.value(true);
  });
}
void main() async{
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Africa/Lagos'));
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await FirebaseAppCheck.instance.activate(
    webProvider: ReCaptchaV3Provider('recaptcha-v3-site-key'),
    androidProvider: AndroidProvider.debug,
    // App Attest only works on a real iPhone, so on the simulator every
    // check failed. Debug builds use Firebase's debug provider instead, which
    // prints a token to register under App Check in the Firebase console.
    // Release builds are unchanged.
    appleProvider: kDebugMode ? AppleProvider.debug : AppleProvider.appAttest,
  );
  await FirebaseApi().initNotifications();
  Workmanager().initialize(callbackDispatcher);
  // The daily reset is retired. It existed to snapshot dailySpend before
  // zeroing it, because the old schema had no per-transaction records to
  // derive from. Totals are now recomputed from those records, so a job that
  // mutates them can only introduce drift -- a missed run lost a day, a
  // repeated run counted one twice. Cancelled rather than merely unregistered,
  // so devices that already scheduled it stop running it.
  Workmanager().cancelByUniqueName("daily_spend_reset");
  Workmanager().registerPeriodicTask(
    "track_daily_spend",
    "trackDailySpend",
    frequency: const Duration(hours: 2),
    initialDelay: const Duration(minutes: 1),
   // existingWorkPolicy: ExistingWorkPolicy.keep,
  );

  runApp( MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_){
          return ProgressBarProvider();
        })
      ],
  child: const MyApp()));
  _easyLoading();

}
int calculateInitialDelay() {
  final now = DateTime.now();
  final nextMidnight = DateTime(now.year, now.month, now.day + 1);
  final difference = nextMidnight.difference(now);
  return difference.inSeconds - 60; // Schedule to run at 11:59 PM local time
}
_easyLoading(){
  EasyLoading.instance
    ..indicatorType = EasyLoadingIndicatorType.wave
    ..loadingStyle = EasyLoadingStyle.custom
    ..indicatorSize = 30.0
    ..radius = 50.0
    ..progressColor = const Color(0xff5AA5E2)
    ..backgroundColor = Colors.transparent
    ..textColor = Colors.cyan
    ..indicatorColor =  Color(0xff5AA5E2)
    ..userInteractions = true
    ..boxShadow = <BoxShadow>[]
    ..dismissOnTap = false;

}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
    final summaryRouter = GoRouter(
      initialLocation:'/root' ,
      routes: [
        GoRoute(
            path: '/root',
            builder: (_, __) => RootPage()
        ),
        GoRoute(
            path: '/deeplink/signIn',
            builder: (_, __) => const SignInPage()
        ),
        GoRoute(
            path: '/deeplink/home',
            builder: (_, __) => HomePage()
        ),
        GoRoute(
            path: '/deeplink/summary',
            builder: (_, __) => const Summary()
        ),
        GoRoute(
            path: '/deeplink/noPassword',
            builder: (_, __) => const NoPasswordSignIn()
        ),
        GoRoute(
            path: '/intro',
            builder: (_, __) => const HowItWorksPage()
        ),
        GoRoute(
            path: '/trackItems',
            builder: (_, __) => const SelectTrackItems()
        ),
        GoRoute(
            // The path is unchanged deliberately. The migration gate, the
            // summary banner and the preparing screen all push it, and the
            // dismissal flag they read is the same one.
            path: '/batchTag',
            builder: (_, __) => const SortFlowPage()
        ),
        GoRoute(
            path: '/pending',
            builder: (_, __) => const PendingPage()
        ),
        GoRoute(
            path: '/preparing',
            builder: (_, __) => const PreparingPage()
        ),
      ],
      // Resolves entry, and nothing more.
      //
      // Its only job is to catch a navigation that lands somewhere in the app
      // before this account's state has been read -- which is what a fresh
      // sign-in is, and how the summary used to get shown without the batch
      // screen ever being offered. Those go to the resolver, which reads the
      // flag and picks the entry route.
      //
      // It deliberately does *not* force the batch screen on anyone. That
      // screen is an offer made on the way in, not a toll gate: pulling a
      // user out of the pending list or the summary to demand they tag
      // twenty counterparties is exactly the behaviour Skip exists to
      // refuse.
      redirect: (BuildContext context, GoRouterState state) {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          OnboardingGate.forget();
          return null; // The sign-in screens run their own flow.
        }

        // Where entry is decided. Redirecting these would be a loop.
        const passThrough = {
          '/root',
          '/intro',
          '/trackItems',
          '/preparing',
          '/batchTag',
        };
        if (passThrough.contains(state.matchedLocation)) return null;

        return OnboardingGate.isKnownFor(user.uid) ? null : '/root';
      },
      // redirect: (BuildContext context, GoRouterState state) async {
      //   final User? user = FirebaseAuth.instance.currentUser;
      //
      //   // Print the incoming deep link URL
      //   final Uri deepLink = state.uri;
      //   final String path = deepLink.path;
      //   final String? continueUrl = deepLink.queryParameters['continueUrl'];
      //
      //   print("Received deep link path: $path");
      //   print("Continue URL: ${Uri.parse(continueUrl!).path}");
      //
      //   // Check if the deep link path contains '/__/auth/action'
      //
      //     if (user == null) {
      //       // If the user is not signed in, redirect to the login page
      //       return '/deeplink/signIn';
      //     } else {
      //       // If the user is signed in, navigate to the continueUrl
      //       if (continueUrl != null) {
      //         // Use the continueUrl for navigation
      //         // Note: Ensure continueUrl is a valid route in your app
      //         return '/deeplink/signIn'; // Extract path for GoRouter redirection
      //       } else {
      //         // Fallback if continueUrl is null
      //         return '/deeplink/summary';
      //       }
      //     }
      //
      //
      //   // If not a specific deep link or other conditions, navigate to home
      //   return null; // Continue with normal navigation
      // },
    );
    return MaterialApp.router(

      debugShowCheckedModeBanner: false,
      routerConfig: summaryRouter,
      title: 'Flutter Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Color(0xff5AA5E2)),
        useMaterial3: true,
        textTheme: GoogleFonts.notoSansTextTheme(
          Theme.of(context).textTheme,
        ),

      ),
      builder: EasyLoading.init(),
    );
  }
}

