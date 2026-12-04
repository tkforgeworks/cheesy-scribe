import 'package:cheesy_scribe/data/models/models.dart';
import 'package:cheesy_scribe/data/repositories/settings_repository.dart';
import 'package:cheesy_scribe/features/about/licenses_screen.dart';
import 'package:cheesy_scribe/features/settings/settings_screen.dart';
import 'package:cheesy_scribe/features/settings/share_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

ThemeMode appThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  testApp('theme and units persist and apply immediately', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = await pumpApp(tester, at: '/settings');
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    for (final g in ['APPEARANCE', 'NOTIFICATIONS', 'ABOUT']) {
      expect(find.text(g), findsOneWidget, reason: g);
    }
    // CSV export was dropped (CHEESE-32 → CHEESE-55): no DATA group.
    expect(find.text('DATA'), findsNothing);
    expect(find.textContaining('CSV'), findsNothing);
    expect(appThemeMode(tester), ThemeMode.system);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(appThemeMode(tester), ThemeMode.dark);
    await tester.tap(find.text('€/kg'));
    await tester.pumpAndSettle();

    final saved = await onDb(tester, () => SettingsRepository(db).load());
    expect(saved.themeMode, ThemeMode.dark);
    expect(saved.units, PriceUnit.eurPerKg);

    // "Restart": a fresh app on the same database comes up dark, and the
    // form's price label follows the unit.
    await pumpApp(tester, at: '/notes/new', db: db);
    expect(appThemeMode(tester), ThemeMode.dark);
    expect(find.text('€/KG'), findsOneWidget);
  });

  testApp('the deferred reminder row is disabled at 45 percent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, at: '/settings');
    final reminder = tester.widget<ListTile>(
      find.byKey(const Key('reminder-row')),
    );
    expect(reminder.enabled, isFalse);
    expect(find.text('Coming soon. The cheese will wait.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    final opacities = tester
        .widgetList<Opacity>(
          find.ancestor(
            of: find.byKey(const Key('reminder-row')),
            matching: find.byType(Opacity),
          ),
        )
        .map((o) => o.opacity);
    expect(opacities, contains(SettingsScreen.disabledOpacity));
  });

  testApp('about group shows the version and opens licenses and About', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, at: '/settings');
    expect(find.text('0.1.0'), findsOneWidget);
    await tester.tap(find.text('Open-source licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensesScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Cheesy Scribe'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'About Cheesy Scribe'), findsOneWidget);
    expect(find.byTooltip('Open menu'), findsOneWidget);
  });

  testApp('share row opens the share sheet with the website link only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shared = <String>[];
    await pumpApp(
      tester,
      at: '/settings',
      share: (text, {subject}) async => shared.add(text),
    );
    expect(find.text(SettingsScreen.shareTitle), findsOneWidget);
    await tester.tap(find.byKey(SettingsScreen.shareRowKey));
    await tester.pump();
    expect(shared, hasLength(1));
    expect(shared.single, contains(shareAppUrl));
    expect(shared.single, isNot(contains('play.google.com')));
    expect(shared.single, isNot(contains('apps.apple.com')));
  });

  testApp('a share sheet that fails to open says so (CHEESE-83)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var calls = 0;
    await pumpApp(
      tester,
      at: '/settings',
      share: (text, {subject}) async {
        calls++;
        throw PlatformException(code: 'no-activity');
      },
    );
    await tester.tap(find.byKey(SettingsScreen.shareRowKey));
    await tester.pump();
    expect(calls, 1);
    expect(tester.takeException(), isNull);
    expect(find.text(SettingsScreen.shareFailedMessage), findsOneWidget);
  });
}
