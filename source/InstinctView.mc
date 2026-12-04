import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// Watchface for the Garmin Instinct 3 Solar (45mm/50mm): 176x176, 1-bpp
// monochrome semi-octagon MIP with a round sub-display cut into the upper-right
// corner.
//
// Layout:
//   - minute bar: 12 boxes near the vertical middle, filling left->right by the
//     minute (each box = 5 min; the current box fills proportionally);
//   - hour bar: 12 boxes below, one solid box per 12-hour value, with vertical
//     ticks marking the sunrise and sunset hours;
//   - minute count above-left of its bar, hour count below-left (equal gaps);
//   - step count with a feet icon at the top, near the sub-display circle;
//   - month / weekday / date at the bottom-right;
//   - large current temperature inside the sub-display circle.
class InstinctView extends WatchUi.WatchFace {

    private const N = 12;
    private const BOX_W = 11;
    private const BOX_H = 11;
    private const STEP = 13;          // BOX_W + within-group gap (2)
    private const GROUP_GAP = 4;      // extra gap after every 3rd box -> groups of three
    private const START_X = 5;        // centers the grouped bar (span 166)
    private const MIN_BOX_Y = 80;     // minute bar (padding below the sub-display circle)
    private const HOUR_BOX_Y = 101;   // hour bar, just below
    private const GAP_NUM = 4;        // gap between a number and its bar
    private const SUN_EXT = 3;        // sun tick overhang above/below the hour boxes

    // Round sub-display cutout (upper-right). r=31; keep text just inside the ring.
    private const SUB_CX = 145;   // nudged +1 right (real-watch circle sits a touch off)
    private const SUB_CY = 30;    // nudged -1 up
    private const SUB_R = 29;

    // Orlando fallback when there's no weather observation position yet.
    private const FALLBACK_LAT = 28.5384;
    private const FALLBACK_LON = -81.3789;
    private const SUN_COSZENITH = -0.01454;   // standard sunrise/sunset

    function initialize() {
        WatchFace.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var clock = System.getClockTime();
        var min = clock.min;
        var h12 = clock.hour % 12;
        if (h12 == 0) { h12 = 12; }

        var wx = Weather.getCurrentConditions();

        // Bars. Minute bar fills by the minute; hour bar by the hour.
        drawBar(dc, MIN_BOX_Y, min / 5.0);
        drawBar(dc, HOUR_BOX_Y, h12);
        drawSunTicks(dc, wx);

        // Big digital time, centered below the hour bar (with padding above it).
        // Respects the device's 12/24-hour setting; sized to the largest number
        // font whose all-digits worst case ("88:88", i.e. 23:59) fits the octagon
        // width at the row's bottom edge.
        var is24 = System.getDeviceSettings().is24Hour;
        var timeStr = (is24 ? clock.hour.format("%02d") : h12.format("%d"))
                      + ":" + min.format("%02d");
        // FONT_NUMBER_THAI_HOT (the largest built-in number font) at y140 — its
        // 126px "23:59" just fits the octagon there. The bars are nudged up so
        // there's comfortable padding above this row.
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(88, 141, Graphics.FONT_NUMBER_THAI_HOT, timeStr,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Top-left stat stack: active minutes, then steps, then date.
        var info = ActivityMonitor.getInfo();
        var steps = (info != null && info.steps != null) ? info.steps : 0;
        drawStat(dc, 13, activeMinutes(info).format("%d"), 1);   // lightning = active minutes
        drawStat(dc, 34, steps.format("%d"), 0);    // footprints = steps
        drawDate(dc);

        // Temperature inside the sub-display circle: current, with low / high below.
        drawCircleTemp(dc, wx);
    }

    // Left x of box i, with an extra GROUP_GAP after every 3rd box (groups of 3).
    private function boxX(i as Number) as Number {
        return START_X + i * STEP + (i / 3) * GROUP_GAP;
    }

    // A row of N boxes. `fill` = how many boxes are filled (fractional): whole
    // part solid, fractional part fills the next box left->right. 1px outlines.
    private function drawBar(dc as Dc, top as Number, fill as Numeric) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        for (var i = 0; i < N; i += 1) {
            var x = boxX(i);
            dc.drawRectangle(x, top, BOX_W, BOX_H);
            var f = fill - i;
            if (f >= 1.0) {
                dc.fillRectangle(x, top, BOX_W, BOX_H);
            } else if (f > 0.0) {
                var w = (BOX_W * f).toNumber();
                if (w > 0) {
                    dc.fillRectangle(x, top, w, BOX_H);
                }
            }
        }
    }

    // A vertical tick on the hour bar marking the next upcoming sun event
    // (whichever of sunrise/sunset comes first). Extends SUN_EXT px above and
    // below the boxes (kept clear of the minute bar).
    private function drawSunTicks(dc as Dc, wx as Weather.CurrentConditions?) as Void {
        var lat = FALLBACK_LAT;
        var lon = FALLBACK_LON;
        if (wx != null && wx.observationLocationPosition != null) {
            var deg = wx.observationLocationPosition.toDegrees();
            lat = deg[0].toFloat();
            lon = deg[1].toFloat();
        }
        var yday = dayOfYear(Gregorian.info(Time.now(), Time.FORMAT_SHORT));
        var sun = sunTimes(yday, lat, lon, SUN_COSZENITH);   // [riseMin, setMin]

        // Pick the event with the smaller time-until (wrapping past midnight).
        var now = System.getClockTime();
        var nowMin = now.hour * 60 + now.min;
        var dRise = (sun[0] - nowMin + 1440) % 1440;
        var dSet = (sun[1] - nowMin + 1440) % 1440;
        var eventMin = dRise <= dSet ? sun[0] : sun[1];

        var hour24 = ((eventMin + 30) / 60) % 24;   // nearest hour
        var hh = hour24 % 12;
        if (hh == 0) { hh = 12; }
        var box = hh - 1;                           // box index for that hour
        var cx = boxX(box) + BOX_W / 2;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(cx, HOUR_BOX_Y - SUN_EXT, cx, HOUR_BOX_Y + BOX_H + SUN_EXT);
    }

    // Weekly active (intensity) minutes, falling back to the day, and to summing
    // moderate + vigorous when the device leaves the precomputed total null.
    private function activeMinutes(info as ActivityMonitor.Info?) as Number {
        if (info == null) {
            return 0;
        }
        var am = info.activeMinutesWeek;
        if (am == null) {
            am = info.activeMinutesDay;
        }
        if (am == null) {
            return 0;
        }
        if (am.total != null) {
            return am.total;
        }
        var mod = am.moderate != null ? am.moderate : 0;
        var vig = am.vigorous != null ? am.vigorous : 0;
        return mod + vig;
    }

    // One stat row, right-aligned at STAT_RIGHT with an icon to the left of the
    // value. iconType 0 = footprints (steps), 1 = lightning (active minutes).
    private const STAT_RIGHT = 92;   // right edge of the stat stack; padding to the circle
    private function drawStat(dc as Dc, cy as Number, valStr as String, iconType as Number) as Void {
        var font = Graphics.FONT_TINY;
        var vw = dc.getTextDimensions(valStr, font)[0];
        var iconW = 11;
        var gap = 4;
        var iconX = STAT_RIGHT - vw - gap - iconW;
        if (iconType == 0) {
            drawFeet(dc, iconX, cy - 7);
        } else {
            drawBolt(dc, iconX + 1, cy - 7);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(STAT_RIGHT, cy, font, valStr,
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Two small staggered footprints (~11x16) with top-left at (ix, iy): each a
    // rounded sole (ball + arch) with a separate heel below it.
    private function drawFeet(dc as Dc, ix as Number, iy as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        // front foot (upper-right)
        dc.fillRoundedRectangle(ix + 6, iy, 5, 7, 2);
        dc.fillRoundedRectangle(ix + 7, iy + 8, 3, 2, 1);   // heel
        // back foot (lower-left)
        dc.fillRoundedRectangle(ix, iy + 5, 5, 7, 2);
        dc.fillRoundedRectangle(ix + 1, iy + 13, 3, 2, 1);
    }

    // A small lightning bolt (~9x14) with top-left at (ix, iy) — intensity minutes.
    private function drawBolt(dc as Dc, ix as Number, iy as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            [ix + 6, iy],
            [ix + 0, iy + 8],
            [ix + 4, iy + 8],
            [ix + 3, iy + 14],
            [ix + 9, iy + 5],
            [ix + 5, iy + 5]
        ]);
    }

    // Month, date and weekday in one right-aligned row, third in the stat stack.
    private function drawDate(dc as Dc) as Void {
        var d = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(STAT_RIGHT, 54, Graphics.FONT_TINY,
                    d.month + " " + d.day.format("%d") + " " + d.day_of_week,
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Sub-display circle: current temp, with the day's low / high below it when
    // available. Each line uses the largest font that fits the circle at its
    // vertical offset.
    private function drawCircleTemp(dc as Dc, wx as Weather.CurrentConditions?) as Void {
        var statute = System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE;
        var cur = conv(wx == null ? null : wx.temperature, statute);
        var lo = conv(wx == null ? null : wx.lowTemperature, statute);
        var hi = conv(wx == null ? null : wx.highTemperature, statute);
        var curStr = (cur != null) ? cur.format("%d") : "--";

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var big = [Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM,
                   Graphics.FONT_NUMBER_MILD, Graphics.FONT_LARGE, Graphics.FONT_MEDIUM,
                   Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];

        if (lo != null && hi != null) {
            // Current temp in the upper half, low / high small in the lower half.
            var dy1 = -9;
            dc.drawText(SUB_CX, SUB_CY + dy1, pickFontForLine(dc, "101", dy1, big),
                        curStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            var dy2 = 12;
            var small = [Graphics.FONT_TINY, Graphics.FONT_XTINY];
            dc.drawText(SUB_CX, SUB_CY + dy2, pickFontForLine(dc, "88 / 88", dy2, small),
                        lo.format("%d") + " / " + hi.format("%d"),
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            dc.drawText(SUB_CX, SUB_CY, pickFontForLine(dc, "101", 0, big), curStr,
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Largest font in `fonts` whose `sizeStr` box fits the circle when centered
    // `dy` from the circle center.
    private function pickFontForLine(dc as Dc, sizeStr as String, dy as Number,
                                     fonts as Array<Graphics.FontType>) as Graphics.FontType {
        var vmax = dy < 0 ? -dy : dy;
        for (var i = 0; i < fonts.size(); i += 1) {
            var dim = dc.getTextDimensions(sizeStr, fonts[i]);
            var hw = dim[0] / 2.0;
            var hh = vmax + dim[1] / 2.0;
            if (hw * hw + hh * hh <= SUB_R * SUB_R) {
                return fonts[i];
            }
        }
        return fonts[fonts.size() - 1];
    }

    private function conv(celsius as Numeric?, statute as Boolean) as Number? {
        if (celsius == null) {
            return null;
        }
        return statute ? (celsius * 9.0 / 5.0 + 32.0 + 0.5).toNumber()
                       : (celsius + 0.5).toNumber();
    }

    private function dayOfYear(info as Gregorian.Info) as Number {
        var cum = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
        var y = info.year as Number;
        var m = (info.month as Number) - 1;
        var leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
        return cum[m] + (info.day as Number) + ((leap && m >= 2) ? 1 : 0);
    }

    // NOAA-style sunrise equation; returns [sunriseMin, sunsetMin] as minutes
    // after local midnight. (Ported from the sibling fr955 face.)
    private function sunTimes(yday as Number, lat as Float, lon as Float,
                              cosZenith as Float) as Array<Number> {
        var gamma = 2.0 * Math.PI * (yday + 10) / 365.0;
        var decl = Math.toRadians(-23.44 * Math.cos(gamma));
        var latR = Math.toRadians(lat);
        var cosW = (cosZenith - Math.sin(latR) * Math.sin(decl)) /
                   (Math.cos(latR) * Math.cos(decl));
        if (cosW > 1.0) { cosW = 1.0; }
        if (cosW < -1.0) { cosW = -1.0; }
        var haMinutes = Math.toDegrees(Math.acos(cosW)) * 4.0;
        var b = 2.0 * Math.PI * (yday - 81) / 364.0;
        var eot = 9.87 * Math.sin(2.0 * b) - 7.53 * Math.cos(b) - 1.5 * Math.sin(b);
        var noonUtc = 720.0 - 4.0 * lon - eot;
        var offset = System.getClockTime().timeZoneOffset / 60;
        var rise = ((noonUtc - haMinutes).toNumber() + offset + 1440) % 1440;
        var set = ((noonUtc + haMinutes).toNumber() + offset + 1440) % 1440;
        return [rise, set];
    }
}
