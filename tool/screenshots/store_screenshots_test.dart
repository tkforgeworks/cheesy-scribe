// Regenerate the store screenshots with
// `flutter test --concurrency=4 --no-pub --update-goldens tool/screenshots/`.
// The scenes use the real app and tour notebook with fake services. Add a
// ScreenshotDevice to _devices with its own output folder to render the
// same scenes at another store size.
import 'dart:ui' as ui;

import 'package:cheesy_scribe/app/widgets/widgets.dart';
import 'package:cheesy_scribe/data/models/models.dart';
import 'package:cheesy_scribe/data/repositories/notes_repository.dart';
import 'package:cheesy_scribe/features/account/backup_status_row.dart';
import 'package:cheesy_scribe/features/notes/widgets/flavor_entry_card.dart';
import 'package:cheesy_scribe/features/notes/widgets/flavor_list.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_core/testing.dart';
import 'package:golden_screenshot/golden_screenshot.dart';
import 'package:image/image.dart' as png;

import '../../test/support.dart';
import '../visual/tour_demo.dart';

const _devices = [
  ScreenshotDevice(
    platform: TargetPlatform.android,
    resolution: Size(1080, 1920),
    pixelRatio: 1.8,
    goldenSubFolder: 'phoneScreenshots/',
    frameBuilder: ScreenshotFrame.androidPhone,
  ),
];

const _session = ForgeSession(userId: 'chuck', email: tourEmail);
const _capture = Key('store-screenshot');

void main() {
  ScreenshotDevice.screenshotsFolder = '../../metadata/\$langCode/images/';
  final banner = WidgetsApp.debugAllowBannerOverride;
  setUp(() => WidgetsApp.debugAllowBannerOverride = false);
  tearDown(() => WidgetsApp.debugAllowBannerOverride = banner);

  for (final device in _devices) {
    void shot(
      String name,
      String route, {
      Future<void> Function(WidgetTester)? prepare,
      bool signedIn = false,
    }) {
      testApp('${device.goldenSubFolder}$name', (tester) async {
        tester.view.physicalSize = device.resolution;
        tester.view.devicePixelRatio = device.pixelRatio;
        addTearDown(tester.view.reset);
        debugDefaultTargetPlatformOverride = device.platform;
        debugDisableShadows = false;
        try {
          final db = openTestDatabase();
          final auth = FakeForgeAuth(
            initial: signedIn
                ? const ForgeAuthState(
                    event: ForgeAuthEvent.initial,
                    session: _session,
                  )
                : ForgeAuthState.signedOut,
          );
          addTearDown(auth.dispose);
          await onDb(tester, () async {
            final repo = NotesRepository(
              db,
              owner: signedIn ? _session.userId : null,
            );
            for (final note in tourNotes) {
              await repo.save(note);
            }
          });
          await pumpApp(
            tester,
            at: route,
            db: db,
            auth: auth,
            backup: signedIn,
            settings: AppSettings(
              displayName: tourDisplayName,
              themeMode: ThemeMode.light,
              memberSince: DateTime(2026, 6, 1),
            ),
            version: tourAppVersion,
          );

          final app = tester.widget<ProviderScope>(
            find.byType(ProviderScope).first,
          );
          await tester.pumpWidget(
            RepaintBoundary(
              key: _capture,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: device.frameBuilder(
                  device: device,
                  frameColors: ScreenshotFrameColors.dark,
                  child: app,
                ),
              ),
            ),
          );
          final statusBar = find.descendant(
            of: find.bySubtype<ScreenshotFrame>(),
            matching: find.byType(Image),
          );
          for (final element in statusBar.evaluate()) {
            final image = element.widget as Image;
            await tester.runAsync(() => precacheImage(image.image, element));
          }
          await tester.pumpAndSettle();
          await prepare?.call(tester);
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(_capture),
          );
          await tester.runAsync(() async {
            final picture = await boundary.toImage(
              pixelRatio: device.pixelRatio,
            );
            try {
              final data = (await picture.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              final rgb = png.Image.fromBytes(
                width: picture.width,
                height: picture.height,
                bytes: data.buffer,
                bytesOffset: data.offsetInBytes,
                numChannels: 4,
              ).convert(numChannels: 3);
              // Flutter rounds the raster up at fractional pixel ratios.
              // Trim any extra edge pixel to the store's exact dimensions.
              final width = device.resolution.width.toInt();
              final height = device.resolution.height.toInt();
              final screenshot = rgb.width == width && rgb.height == height
                  ? rgb
                  : png.copyCrop(rgb, x: 0, y: 0, width: width, height: height);
              expect(screenshot.width, width);
              expect(screenshot.height, height);
              await expectLater(
                png.encodePng(screenshot),
                device.matchesGoldenFile(name),
              );
            } finally {
              picture.dispose();
            }
          });
        } finally {
          debugDefaultTargetPlatformOverride = null;
          debugDisableShadows = true;
        }
      });
    }

    shot('1_flavor_wheel', '/notes/new', prepare: _scoreFlavors);
    shot('2_guided_tasting', '/notes/new', prepare: _fillForm);
    shot('3_finished_note', '/notes/${tourFeatured.id}');
    shot('4_cheese_styles', '/library');
    shot('5_journal', '/notes');
    shot('6_works_offline', '/library/bloomy-rind');
    shot(
      '7_backup',
      '/settings',
      signedIn: true,
      prepare: (tester) async {
        expect(find.text(BackupStatusRow.upToDate), findsOneWidget);
        expect(find.text('Last synced just now'), findsOneWidget);
        expect(find.text('BACKUP').hitTestable(), findsOneWidget);
      },
    );
  }
}

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is JournalField && w.label == label),
  matching: find.byType(TextField),
);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _fillForm(WidgetTester tester) async {
  final note = tourFeatured;
  await tester.enterText(_field('Cheese name'), note.cheeseName);
  await tester.enterText(_field('Creamery'), note.creamery!);
  await tester.enterText(_field('Origin'), note.origin!);
  await _tap(tester, _field('Date'));
  await _tap(tester, find.byTooltip('Switch to input'));
  final date = find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.byType(TextField),
  );
  final localizations = MaterialLocalizations.of(tester.element(date));
  await tester.enterText(date, localizations.formatCompactDate(note.tastedAt));
  await _tap(tester, find.text('OK'));
  await _tap(tester, _field('Rind'));
  await _tap(tester, find.text(note.rind!.label).last);
  await tester.enterText(_field('Price'), note.price!.toStringAsFixed(0));
  await _tap(tester, _field('Style'));
  await _tap(tester, find.text('Bloomy rind').last);
  await tester.enterText(_field('Verdict'), note.verdict!);
  // Cow is selected by default.
  await _tap(tester, find.text('Raw'));
  final stars = find.descendant(
    of: find.byType(StarRating),
    matching: find.byType(GestureDetector),
  );
  await _tap(tester, stars.at(note.rating - 1));
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _scoreFlavors(WidgetTester tester) async {
  await _fillForm(tester);
  final notes = _field('Notes');
  await tester.scrollUntilVisible(
    notes,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.enterText(notes, tourFeatured.notes);
  await tester.scrollUntilVisible(
    find.byType(FlavorEntryCard),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await _tap(tester, find.text('List'));
  for (final MapEntry(key: flavor, value: score)
      in tourFeatured.flavors.entries) {
    await _tap(tester, find.byKey(FlavorList.pipKey(flavor, score)));
  }
  await _tap(tester, find.text('Wheel'));
  await tester.ensureVisible(find.byType(FlavorEntryCard));
}
