import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zee_power_toys/hud/hud_root.dart';
import 'package:zee_power_toys/hud/speedcam_radar_widget.dart';
import 'package:zee_power_toys/services/config_store.dart';
import 'package:zee_power_toys/services/fakes/fake_car_signals.dart';

import '../support/harness.dart';

const _batteryKeys = <String>[
  'battery-icon',
  'battery-pct-text',
  'battery-temp-text',
  'charging-stats',
  'hud-media-reserved',
];

void main() {
  setUp(useMockPrefs);

  Future<Rect> pump(
    WidgetTester tester,
    BatteryConfig battery, {
    required bool media,
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final signals = FakeCarSignals();
    await tester.pumpWidget(
      wrapWithProviders(
        const HudRoot(forceDemoSpeedcam: true),
        config: AppConfig(
          battery: battery,
          media: MediaConfig(showMedia: media),
        ),
        signals: signals,
        scaffold: true,
        localizations: false,
      ),
    );
    signals.emitBattery(levelPct: 72, tempC: 22);
    signals.emitCharge(charging: true, kw: 11);
    await tester.pump();
    await tester.pump();
    return tester.getRect(find.byType(SpeedcamRadarWidget));
  }

  for (final look in BatteryLook.values) {
    for (final size in <double>[1.0, 1.5, 2.0, 2.5]) {
      for (final media in <bool>[false, true]) {
        testWidgets('radar clears battery: ${look.name} $size media=$media', (
          tester,
        ) async {
          final radar = await pump(
            tester,
            const BatteryConfig().withLook(look).copyWith(sizeScale: size),
            media: media,
          );
          var found = 0;
          for (final key in _batteryKeys) {
            final finder = find.byKey(ValueKey(key));
            if (finder.evaluate().isEmpty) continue;
            found++;
            expect(
              radar.overlaps(tester.getRect(finder)),
              isFalse,
              reason: '$key ${tester.getRect(finder)} under radar $radar',
            );
          }
          expect(found, greaterThan(0));
        });
      }
    }
  }
}
