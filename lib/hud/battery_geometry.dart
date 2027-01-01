import 'dart:ui' show Rect;

import '../services/config_store.dart'
    show
        BatteryConfig,
        BatteryContentMode,
        BatteryPlacement,
        BatteryStyle,
        batteryPlacementAnchorsBottom;

// ---------------------------------------------------------------------------
// Battery cluster geometry — pure functions for HudRoot placement.
//
// Mirrors blinker_geometry / minimap_viewport: sizing/placement math lives
// here so relationship tests can assert rects without pumping the widget tree.
// The BATTERY slot is a tall-narrow box; BatteryWidget fits its cluster
// (icon + % + temp + charging kW + fixed media label row + bar) inside it.
// While charging the slot grows (0067). Media (0123) reserves its row whenever
// "show media" is on, playing or not, so battery/temp never move on play/stop.
// Temp/charging/media move with the cluster (children of BatteryWidget).
// ---------------------------------------------------------------------------

/// Slot width as a fraction of Safe Area width (today's hard-coded 12%).
const double kBatterySlotWidthFrac = 0.12;

/// Slot height as a fraction of Safe Area height (today's hard-coded 60%).
const double kBatterySlotHeightFrac = 0.6;

/// Taller slot while charging so bolt/kW + SoC + temp stay legible (0067).
/// Non-charging keeps [kBatterySlotHeightFrac]; FittedBox was crushing the
/// 3-line cluster into the 2-line box.
const double kBatterySlotHeightFracCharging = 0.82;

/// Slightly wider while charging so kW digits are not clipped.
const double kBatterySlotWidthFracCharging = 0.15;

/// Wider when media chrome is shown (reserved label row + bar above pack, 0123).
const double kBatterySlotWidthFracMedia = 0.22;

/// Taller when media chrome stacks above bat/temp (0123 grow-up).
const double kBatterySlotHeightFracMedia = 0.88;

/// Wider when own-range estimate toggle is ON so `N% · N km` stays one line
/// (0107 — Tablet dens320 / justText + default pack).
const double kBatterySlotWidthFracOwnRange = 0.18;

/// Height/width fracs for the cluster given charging + [sizeScale].
///
/// 0067b: multiply baseline (and charging) fracs by [sizeScale] so the slot
/// grows with the slider. Without this, FittedBox(scaleDown) inside a fixed
/// slot reverses growth past ~1.5× (content bigger than box → crush).
/// 0107: when [ownRangeEstimate] is on, width uses at least
/// [kBatterySlotWidthFracOwnRange] so SoC+range does not wrap.
({double widthFrac, double heightFrac}) batteryClusterSlotFracs({
  required bool chargingStatsVisible,
  bool mediaChromeVisible = false,
  double sizeScale = 1.0,
  bool ownRangeEstimate = false,
}) {
  final scale = sizeScale.clamp(0.5, 2.5);
  var baseW = chargingStatsVisible
      ? kBatterySlotWidthFracCharging
      : kBatterySlotWidthFrac;
  if (mediaChromeVisible && baseW < kBatterySlotWidthFracMedia) {
    baseW = kBatterySlotWidthFracMedia;
  }
  if (ownRangeEstimate && baseW < kBatterySlotWidthFracOwnRange) {
    baseW = kBatterySlotWidthFracOwnRange;
  }
  var baseH = kBatterySlotHeightFrac;
  if (chargingStatsVisible) {
    baseH += kBatterySlotHeightFracCharging - kBatterySlotHeightFrac;
  }
  if (mediaChromeVisible) {
    baseH += kBatterySlotHeightFracMedia - kBatterySlotHeightFrac;
  }
  // Cap so we never overflow Safe Area (width ≤ 0.28, height ≤ 0.95).
  return (
    widthFrac: (baseW * scale).clamp(0.08, 0.28),
    heightFrac: (baseH * scale).clamp(0.35, 0.95),
  );
}

/// Whether [placement] anchors the cluster on the left Safe-Area edge.
bool batteryPlacementIsLeft(BatteryPlacement placement) =>
    placement == BatteryPlacement.left;

/// Computes the on-screen rect for the BATTERY cluster slot inside a Safe
/// Area of size [saW] × [saH].
///
/// For top-anchored presets ([BatteryPlacement.left] / [right] / [rightTop]):
/// [vertFrac] is the **top** edge of the slot as a fraction of [saH] (0 = top).
/// Growing [heightFrac] pushes the bottom edge down.
///
/// For bottom-anchored presets ([BatteryPlacement.rightBottom], 0120):
/// [vertFrac] is the pad from the Safe Area **bottom** to the slot bottom.
/// The painted cluster grows upward inside this stable slot. Optional rows
/// change content height, not the slot's bottom edge or available height.
///
/// [sidePadFrac] is the inward padding from the active edge (left for
/// [BatteryPlacement.left], right otherwise), as a fraction of [saW].
/// [horizBiasFrac] shifts both edges toward the right when positive (same
/// convention as [BlinkerConfig.horizBiasFrac]).
Rect batteryClusterRect({
  required double saW,
  required double saH,
  required BatteryPlacement placement,
  required double vertFrac,
  required double sidePadFrac,
  double horizBiasFrac = 0.0,
  double widthFrac = kBatterySlotWidthFrac,
  double heightFrac = kBatterySlotHeightFrac,
}) {
  if (saW <= 0 || saH <= 0) return Rect.zero;

  final w = (saW * widthFrac).clamp(0.0, saW);
  final hWanted = (saH * heightFrac).clamp(0.0, saH);
  final double top;
  final double h;
  if (batteryPlacementAnchorsBottom(placement)) {
    // Bottom edge fixed. The slot fills the available height above that edge
    // so base and optional rows share one stable bottom-anchored layout region.
    final bottomPad = (saH * vertFrac).clamp(0.0, saH);
    final bottom = (saH - bottomPad).clamp(0.0, saH);
    h = bottom;
    top = 0.0;
  } else {
    top = (saH * vertFrac).clamp(0.0, saH);
    h = hWanted.clamp(0.0, saH - top);
  }
  final isLeft = batteryPlacementIsLeft(placement);
  final bias = saW * horizBiasFrac;
  final pad = isLeft
      ? (saW * sidePadFrac + bias).clamp(0.0, saW)
      : (saW * sidePadFrac - bias).clamp(0.0, saW);
  final left = isLeft ? pad : (saW - pad - w).clamp(0.0, saW);
  return Rect.fromLTWH(left, top, w, h);
}

/// Natural (unscaled) height of the cluster BatteryWidget paints, padding
/// included. Mirrors its row sizes; the radar overlap test guards drift.
/// An upper bound: FittedBox may scale the cluster down, never up.
double batteryClusterContentHeight({
  required BatteryConfig config,
  required bool chargingStatsVisible,
  required bool mediaRowReserved,
}) {
  final base = 20.0 * config.sizeScale;
  var rows = mediaRowReserved ? 1.01 : 0.0; // label + gap + bar + spacing
  if (config.showBattery) {
    final icon = config.contentMode != BatteryContentMode.textOnly;
    final pctBelow =
        config.contentMode != BatteryContentMode.iconOnly &&
        !(icon && config.style == BatteryStyle.pctInside);
    if (chargingStatsVisible) rows += 1.0; // kW + spacing
    if (icon) rows += 1.0;
    if (pctBelow) rows += icon ? 0.67 : 0.55;
    // Without an icon the temperature shares the % row.
    if (config.showTemp && (icon || !pctBelow)) rows += 0.63;
  }
  return rows == 0 ? 0 : base * (rows + 0.6);
}

/// Places the speedcam radar so it never covers a bottom-right battery
/// cluster: at [defaultTop] when clear, else moved up just enough, else (no
/// room above) moved left of the battery slot.
({double top, double right}) speedcamRadarPosition({
  required double saW,
  required double saH,
  required double radarHeight,
  required double defaultTop,
  required double defaultRight,
  required Rect batteryRect,
  required double batteryBottomPad,
  required double batteryContentHeight,
}) {
  if (batteryContentHeight <= 0) {
    return (top: defaultTop, right: defaultRight);
  }
  final gap = saH * 0.02;
  final contentTop = saH - batteryBottomPad - batteryContentHeight;
  final clearTop = contentTop - gap - radarHeight;
  if (clearTop >= defaultTop) return (top: defaultTop, right: defaultRight);
  if (clearTop >= 0) return (top: clearTop, right: defaultRight);
  return (top: defaultTop, right: saW - batteryRect.left + gap);
}

/// Outline stroke for the pack painter (squarish corners from 0056; stroke
/// toned down in 0063 — was bodyH*0.14). Shared with dual-color % clip (0062).
double batteryPackStrokeW(double bodyH) => bodyH * 0.08;

/// Inner padding from outline stroke to continuous-fill rect.
/// 0123 follow-up: tighter fill↔outline gap (was bodyH*0.08 extra).
double batteryPackInnerPad(double bodyH) =>
    batteryPackStrokeW(bodyH) + bodyH * 0.04;

/// Height of the continuous-fill / inner pack area (0063: % glyph target).
double batteryPackInnerH(double bodyH) =>
    bodyH - batteryPackInnerPad(bodyH) * 2;

/// X of the continuous-fill right edge inside a pack of [bodyW]×[bodyH].
///
/// Matches `_BatteryPainter` continuous fill. Used to clip dual-color % text
/// (black on filled portion, white on empty) at the fill boundary.
double batteryPackFillEdgeX({
  required double bodyW,
  required double bodyH,
  required double fillFrac,
}) {
  final innerPad = batteryPackInnerPad(bodyH);
  final innerW = bodyW - innerPad * 2;
  if (innerW <= 0) return 0.0;
  final f = fillFrac.clamp(0.0, 1.0);
  return innerPad + innerW * f;
}
