import 'package:cheesy_scribe/app/theme/scribe_theme.dart';
import 'package:cheesy_scribe/data/db/app_database.dart';
import 'package:cheesy_scribe/data/forge_providers.dart';
import 'package:cheesy_scribe/data/models/models.dart';
import 'package:cheesy_scribe/data/providers.dart';
import 'package:cheesy_scribe/data/repositories/library_repository.dart';
import 'package:cheesy_scribe/data/repositories/settings_repository.dart';
import 'package:cheesy_scribe/data/sync/profile_payload.dart';
import 'package:cheesy_scribe/data/sync/sync_providers.dart';
import 'package:cheesy_scribe/features/feedback/feedback_client.dart';
import 'package:cheesy_scribe/features/settings/share_app.dart';
import 'package:cheesy_scribe/features/tour/tour_screen.dart';
import 'package:cheesy_scribe/main.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/testing.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Wraps [child] in a themed MaterialApp + Scaffold for atom tests.
Widget wrap(Widget child, {bool dark = false}) => MaterialApp(
  theme: ScribeTheme.light(),
  darkTheme: ScribeTheme.dark(),
  themeMode: dark ? ThemeMode.dark : ThemeMode.light,
  home: Scaffold(body: Center(child: child)),
);

/// A fresh in-memory database, closed when the test ends.
AppDatabase openTestDatabase() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

/// The device every test's feedback form reports.
const testDevice = FeedbackDevice(
  os: 'Android 16 (SDK 36)',
  model: 'Google Pixel 9',
);

/// Boots the real app on an in-memory database with mocked package info.
/// [settings] is saved before the first frame. [feedbackHttp] answers the
/// feedback relay; without one, any network call fails the test. The bundled cheese library
/// is pre-loaded on the real event loop (asset I/O never completes on the
/// fake clock) so style pickers and counts resolve under `pumpAndSettle`.
///
/// The backend is always a fake (CHEESE-59): [auth] drives sign-in state
/// (a fresh signed-out `FakeForgeAuth` by default), [accounts] the
/// account row (a `FakeForgeAccounts` over [auth] by default) and [remote]
/// the server's notes table (a `FakeForgeEntriesRepository`, CHEESE-62).
/// Pass `backup: false` for a build with no configuration, where all three
/// are null and the app says backup isn't available. [version] is what
/// package info reports (the tour renders pass the release they show).
/// [tourSeen] marks the first-use tour as done so it doesn't cover the
/// screen under test; pass false to see it open on launch (CHEESE-49).
/// [settingsRepository] replaces the app's settings repository (a slow or
/// failing one, CHEESE-83); seeding above still uses the real one.
/// Returns the database so tests can seed or inspect it.
Future<AppDatabase> pumpApp(
  WidgetTester tester, {
  String at = '/notes',
  AppDatabase? db,
  AppSettings? settings,
  http.Client? feedbackHttp,
  ShareText? share,
  FakeForgeAuth? auth,
  FakeForgeAccounts? accounts,
  FakeForgeEntriesRepository<TastingNote>? remote,
  FakeForgeEntriesRepository<ProfilePayload>? remoteProfile,
  bool backup = true,
  String version = '0.1.0',
  bool tourSeen = true,
  SettingsRepository Function(AppDatabase db)? settingsRepository,
}) async {
  final database = db ?? openTestDatabase();
  final library = LibraryRepository();
  final fakeAuth = auth ?? FakeForgeAuth();
  if (auth == null) addTearDown(fakeAuth.dispose);
  final fakeAccounts = accounts ?? FakeForgeAccounts(fakeAuth);
  final fakeRemote =
      remote ?? FakeForgeEntriesRepository<TastingNote>(fakeAuth);
  final fakeProfile =
      remoteProfile ?? FakeForgeEntriesRepository<ProfilePayload>(fakeAuth);
  await tester.runAsync(() async {
    final repo = SettingsRepository(database);
    if (settings != null) await repo.save(settings);
    // Merged into what is stored, so a re-launch on the same database
    // keeps the settings the test saved.
    if (tourSeen) {
      await repo.update((s) => s.copyWith(tourVersion: TourScreen.version));
    }
    await library.load();
  });
  PackageInfo.setMockInitialValues(
    appName: 'Cheesy Scribe',
    packageName: 'com.tkforgeworks.cheesy_scribe',
    version: version,
    buildNumber: '1',
    buildSignature: '',
  );
  // Fresh keys so a second pumpApp in the same test is a real restart
  // (otherwise the old State, and its router, would be reused).
  final restart = UniqueKey();
  await tester.pumpWidget(
    ProviderScope(
      key: restart,
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        libraryRepositoryProvider.overrideWithValue(library),
        if (settingsRepository != null)
          settingsRepositoryProvider.overrideWithValue(
            settingsRepository(database),
          ),
        feedbackHttpClientProvider.overrideWithValue(
          feedbackHttp ??
              MockClient((request) async {
                fail('Unexpected network call: ${request.url}');
              }),
        ),
        shareAppProvider.overrideWithValue(
          share ??
              (text, {subject}) async {
                fail('Unexpected share: $text');
              },
        ),
        feedbackDeviceProvider.overrideWith((ref) async => testDevice),
        forgeAuthProvider.overrideWithValue(backup ? fakeAuth : null),
        forgeAccountsProvider.overrideWithValue(backup ? fakeAccounts : null),
        remoteNotesProvider.overrideWithValue(backup ? fakeRemote : null),
        remoteProfileProvider.overrideWithValue(backup ? fakeProfile : null),
      ],
      child: ScribeApp(key: ValueKey(restart), initialLocation: at),
    ),
  );
  await tester.pumpAndSettle();
  return database;
}

/// `testWidgets` for tests that call [pumpApp]. Drift schedules a
/// zero-length timer when its query streams are cancelled, which happens
/// when the tree is torn down; flutter_test then fails on "pending timers"
/// and `db.close()` waits forever on the fake clock. Unmounting the app
/// and pumping once inside the test flushes it first.
void testApp(
  String description,
  Future<void> Function(WidgetTester tester) body,
) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      // A zero-length timer only fires when the fake clock advances; a few
      // ticks, since a cancel can queue another (the sync coordinator's
      // subscriptions, CHEESE-62).
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
    }
  });
}

/// Runs a database call from inside a widget test. Drift's futures and
/// stream cancellations must not run on flutter_test's fake clock: a
/// stream read with `.first` on the fake zone leaves `db.close()` waiting
/// forever at teardown. `runAsync` executes [op] on the real event loop.
Future<T> onDb<T>(WidgetTester tester, Future<T> Function() op) async =>
    (await tester.runAsync(op)) as T;

/// A deep link arriving while the app runs: the engine's
/// `pushRouteInformation`, which is how Android hands an opened
/// `com.tkforgeworks.cheesyscribe://auth-callback/?code=…` link to the
/// router (a cold start passes it as the initial location instead).
Future<void> openLink(WidgetTester tester, String location) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      MethodCall('pushRouteInformation', <String, dynamic>{
        'location': location,
        'state': null,
      }),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// The Android system back button/gesture: the engine's `popRoute`, which
/// go_router's delegate answers (unlike `tester.pageBack()`, which taps the
/// app bar's back button).
Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      const MethodCall('popRoute'),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}
