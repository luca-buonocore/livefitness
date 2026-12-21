import ActivityKit
import CoreMotion
import SwiftUI
import WidgetKit

// The app writes these values through home_widget into the shared app group.
/// The shared container with the app. SideStore and AltStore re-sign it
/// under a new name (the original plus the team ID) and write that name in
/// ALTAppGroups in Info.plist: look there first, in the widget and in the app.
private let group: String = {
  let base = "group.com.live.livefitness"
  func pick(_ b: Bundle?) -> String? {
    (b?.object(forInfoDictionaryKey: "ALTAppGroups") as? [String])?.first { $0.hasPrefix(base) }
  }
  let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
  return pick(Bundle.main) ?? pick(Bundle(url: app)) ?? base
}()
private let green = Color(red: 15 / 255, green: 138 / 255, blue: 79 / 255)
private let ink = Color(red: 14 / 255, green: 14 / 255, blue: 14 / 255)

struct DayEntry: TimelineEntry {
  let date: Date
  let days: Int
  let streak: Int
  /// Today's steps, formatted ("5.126"), and whether the steps lead the day.
  let stepsNow: String
  let label: String
  let progress: String
  let line: String
  let fraction: Double
  let color: Color
  /// Bruno's picture in the widget's own assets, e.g. "bruno-felice-3".
  let bruno: String
  // the large widget
  let steps: (String, Double)
  let gym: (String, Double)
  let bike: (String, Double)
  /// Last 14 days, oldest first: o done, i frozen, x stopped, - none, t today open.
  let cal: [Character]

  static let placeholder = DayEntry(
    date: Date(), days: 12, streak: 4, stepsNow: "4.200", label: "giorni di allenamento", progress: "4.200 di 7.000 passi",
    line: "Il 13 non si fa da solo.", fraction: 0.6, color: green, bruno: "bruno-felice-0",
    steps: ("4.200 di 7.000", 0.6), gym: ("0 di 40 min", 0), bike: ("0 di 20 min", 0),
    cal: Array("--xooooooiooot"))
}

private func hexColor(_ s: String) -> Color {
  let v = Int(s, radix: 16) ?? 0x0F8A4F
  return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

/// The same colours as the app's scene: green, yellowing from 16, yellow
/// at 20, orange after a stopped day, red from the second.
private func mix(_ a: Int, _ b: Int, _ t: Double) -> Color {
  func ch(_ v: Int, _ s: Int) -> Double { Double((v >> s) & 0xFF) / 255 }
  let k = min(max(t, 0), 1)
  return Color(red: ch(a, 16) + (ch(b, 16) - ch(a, 16)) * k,
               green: ch(a, 8) + (ch(b, 8) - ch(a, 8)) * k,
               blue: ch(a, 0) + (ch(b, 0) - ch(a, 0)) * k)
}

/// As in the app (lib/core/scene.dart): where the day should be by [hour],
/// and how far behind it is, 0 to 1.
func worryOf(_ progress: Double, hour: Double) -> Double {
  let expected = min(max((hour - 10) / 10, 0), 1)
  return min(max((expected - progress) / 0.6, 0), 1)
}

private func moodLook(_ mood: String, hour: Double, progress: Double = 0) -> (pose: String, color: Color) {
  switch mood {
  case "festa", "ritorno": return ("bruno-esulta-0", hexColor("0F8A4F"))
  case "carica": return ("bruno-felice-0", hexColor("0F8A4F"))
  case "attesa":
    let w = worryOf(progress, hour: hour)
    let pose = progress >= 0.7 && w < 0.2 ? "bruno-esulta-0"
      : w < 0.2 ? "bruno-felice-0" : w < 0.55 ? "bruno-felice-3" : "bruno-deluso-6"
    let color = w < 0.5 ? mix(0x0F8A4F, 0x3C9C11, w * 2) : mix(0x3C9C11, 0xAF9913, (w - 0.5) * 2)
    return (pose, color)
  case "promemoria": return ("bruno-deluso-6", hexColor("AF9913"))
  case "congelato": return ("bruno-felice-3", hexColor("B85D14"))
  case "ieri": return ("bruno-deluso-6", hexColor("B85D14"))
  default: return ("bruno-esausto-9", hexColor("C11B15"))  // dramma, nascosta
  }
}

private func dayKey(_ d: Date) -> String {
  let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
  return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

private func dateOf(_ key: String) -> Date? {
  let f = DateFormatter()
  f.calendar = Calendar.current
  f.timeZone = TimeZone.current
  f.dateFormat = "yyyy-MM-dd"
  return f.date(from: key)
}

private func fmt(_ n: Int) -> String {
  let f = NumberFormatter()
  f.numberStyle = .decimal
  f.groupingSeparator = "."
  f.usesGroupingSeparator = true
  return f.string(from: NSNumber(value: n)) ?? "\(n)"
}

/// Bruno's line when the widget knows more steps than the app wrote.
/// Same rule as the app: "round the block" only when it is one.
private func attesaLine(missing: Int, progress: Double, hour: Double) -> String {
  let m = fmt(max(missing, 0))
  if progress >= 0.7 { return "\(m) passi. Praticamente un giro dell’isolato." }
  if worryOf(progress, hour: hour) > 0.5 { return "Siamo un po’ indietro. Mancano \(m) passi." }
  if progress >= 0.35 { return "Metà fatta! Ne mancano \(m)." }
  return "Si comincia! Mancano \(m) passi."
}

struct DayProvider: TimelineProvider {
  /// The day as the app last wrote it, moved on to [now]: at 16 and 20 the
  /// colour changes, after midnight an undone day becomes a stopped one.
  func read(at now: Date = Date(), liveSteps: Int? = nil) -> DayEntry {
    let d = UserDefaults(suiteName: group)
    let cal = Calendar.current
    let hour = Double(cal.component(.hour, from: now)) + Double(cal.component(.minute, from: now)) / 60
    let days = d?.integer(forKey: "days") ?? 0
    var mood = d?.string(forKey: "mood") ?? "carica"
    var line = d?.string(forKey: "line") ?? ""
    var progress = d?.string(forKey: "progress") ?? "Apri l’app per iniziare"
    var fraction = d?.double(forKey: "fraction") ?? 0
    var steps = (d?.string(forKey: "stepsText") ?? "0 di 7.000", d?.double(forKey: "stepsFrac") ?? 0)
    var gym = (d?.string(forKey: "gymText") ?? "0 di 40 min", d?.double(forKey: "gymFrac") ?? 0)
    var bike = (d?.string(forKey: "bikeText") ?? "0 di 20 min", d?.double(forKey: "bikeFrac") ?? 0)
    var days14 = Array(d?.string(forKey: "cal") ?? String(repeating: "-", count: 13) + "t")
    let done = d?.bool(forKey: "done") ?? false
    let idle = d?.integer(forKey: "idle") ?? 0
    let goal = 7000
    var stepCount = d?.integer(forKey: "steps") ?? 0

    var gap = 0
    if let key = d?.string(forKey: "stateDay"), let then = dateOf(key) {
      gap = max(0, cal.dateComponents([.day], from: cal.startOfDay(for: then), to: cal.startOfDay(for: now)).day ?? 0)
    }
    if gap == 0 {
      // same day: only the evening can change things
      if !done && (mood == "carica" || mood == "attesa") && hour >= 20 {
        mood = "promemoria"
        line = d?.string(forKey: "line_promemoria") ?? line
      }
    } else {
      let stopped = done ? gap - 1 : idle + gap
      if stopped == 0 {
        mood = hour >= 20 ? "promemoria" : hour >= 16 ? "attesa" : "carica"
        line = d?.string(forKey: hour >= 20 ? "line_promemoria" : "line_carica") ?? line
      } else if stopped == 1 {
        mood = "ieri"
        line = d?.string(forKey: "line_ieri") ?? line
      } else {
        mood = "dramma"
        line = d?.string(forKey: "line_dramma") ?? line
      }
      progress = "0 di 7.000 passi"
      fraction = 0
      stepCount = 0
      steps = ("0 di 7.000", 0)
      gym = ("0 di 40 min", 0)
      bike = ("0 di 20 min", 0)
      // the open day closes as stopped, the days between too
      if let last = days14.popLast() { days14.append(last == "t" ? "x" : last) }
      for i in 0..<gap { days14.append(i == gap - 1 ? "t" : "x") }
      days14 = Array(days14.suffix(14))
    }
    // the phone's own step count, read by the widget: newer than the app's
    let open = !done && ["carica", "attesa", "promemoria", "ieri", "dramma", "nascosta", "congelato"].contains(mood)
    if let live = liveSteps, live > stepCount {
      stepCount = live
      let f = Double(live) / Double(goal)
      steps = ("\(fmt(live)) di 7.000", f)
      if f > fraction {
        fraction = f
        progress = "\(fmt(live)) di 7.000 passi"
      }
      if open && f >= 1 {
        mood = "festa"
        line = "7.000 passi! Apri l’app e prenditi il pezzo nuovo."
      } else if open && (mood == "carica" || mood == "attesa") {
        mood = "attesa"
        line = attesaLine(missing: goal - live, progress: fraction, hour: hour)
      } else if open && mood == "promemoria" {
        line = "È sera. Mancano \(fmt(goal - live)) passi, ce la fai."
      }
    }
    let look = moodLook(mood, hour: hour, progress: fraction)
    return DayEntry(
      date: now, days: days, streak: d?.integer(forKey: "streak") ?? 0, stepsNow: fmt(stepCount),
      label: d?.string(forKey: "label") ?? "giorni di allenamento",
      progress: progress, line: line, fraction: fraction, color: look.color, bruno: look.pose,
      steps: steps, gym: gym, bike: bike, cal: days14)
  }

  func placeholder(in context: Context) -> DayEntry { .placeholder }
  func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
    todaySteps { completion(read(liveSteps: $0)) }
  }

  /// Today's steps straight from the phone's motion chip. Works even when
  /// the app has not written anything; nil without permission.
  func todaySteps(_ done: @escaping (Int?) -> Void) {
    guard CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .authorized else {
      done(nil)
      return
    }
    let p = CMPedometer()
    p.queryPedometerData(from: Calendar.current.startOfDay(for: Date()), to: Date()) { data, _ in
      done(data?.numberOfSteps.intValue)
      _ = p  // keep it alive until the answer
    }
  }

  /// Now, then each half hour for two hours and 16:00, 20:00 and midnight
  /// ahead; asks again in 15 minutes for fresh steps.
  func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
    todaySteps { live in
      let cal = Calendar.current
      let now = Date()
      let today = cal.startOfDay(for: now)
      var dates = [now]
      for k in 1...4 { dates.append(now.addingTimeInterval(Double(k) * 1800)) }
      for dayOffset in 0...2 {
        let base = cal.date(byAdding: .day, value: dayOffset, to: today)!
        for h in [0, 16, 20] {
          if let t = cal.date(byAdding: .hour, value: h, to: base), t > now { dates.append(t) }
        }
      }
      dates.sort()
      // the steps read now belong to today only
      let entries = dates.map { t in read(at: t, liveSteps: cal.isDate(t, inSameDayAs: now) ? live : nil) }
      completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
    }
  }
}

// ---------------------------------------------------------------------------
// Home screen
// ---------------------------------------------------------------------------

private let paper = Color(red: 243 / 255, green: 243 / 255, blue: 243 / 255)

/// Flat bar with square ends, as in the app.
struct Bar: View {
  let value: Double
  let color: Color
  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .leading) {
        Rectangle().fill(paper)
        Rectangle().fill(color).frame(width: g.size.width * min(max(value, 0), 1))
      }
    }
    .frame(height: 8)
  }
}

struct HomeView: View {
  @Environment(\.widgetFamily) var family
  let e: DayEntry

  func activity(_ name: String, _ v: (String, Double)) -> some View {
    VStack(spacing: 5) {
      HStack {
        Text(name).font(.system(size: 13, weight: .bold))
        Spacer()
        Text(v.0).font(.system(size: 13, weight: .bold))
      }
      .foregroundColor(ink)
      Bar(value: v.1, color: e.color)
    }
  }

  var calendar: some View {
    let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
    return LazyVGrid(columns: cols, spacing: 5) {
      ForEach(0..<14, id: \.self) { i in
        let c: Character = i < e.cal.count ? e.cal[i] : "-"
        ZStack {
          Rectangle().fill(c == "o" ? e.color : paper)
          if c == "i" { Rectangle().strokeBorder(e.color, lineWidth: 2) }
          if c == "t" { Rectangle().strokeBorder(ink, lineWidth: 2) }
        }
        .frame(height: 24)
      }
    }
  }

  var body: some View {
    Group {
      switch family {
      case .systemSmall:
        ZStack(alignment: .topTrailing) {
          Image(e.bruno).resizable().scaledToFit().frame(width: 62, height: 62).offset(x: 6, y: -6)
          VStack(alignment: .leading, spacing: 0) {
            Text(e.stepsNow).font(.system(size: 32, weight: .heavy)).foregroundColor(ink)
              .minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: 92, alignment: .leading)
            Text("passi oggi").font(.system(size: 13, weight: .bold)).foregroundColor(.gray)
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline) {
              Text("\(min(Int((e.fraction * 100).rounded(.down)), 100))%").font(.system(size: 13, weight: .heavy))
              Spacer()
              Text("\(e.days) giorni").font(.system(size: 12, weight: .bold)).foregroundColor(.gray)
            }
            .foregroundColor(ink).padding(.bottom, 5)
            Bar(value: e.fraction, color: e.color)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      case .systemLarge:
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 6) {
            Image(e.bruno).resizable().scaledToFit().frame(width: 118, height: 118).padding(.leading, -8)
            VStack(alignment: .leading, spacing: 6) {
              Text("\(e.days)").font(.system(size: 48, weight: .heavy)).foregroundColor(ink)
                .minimumScaleFactor(0.6).lineLimit(1)
              Text(e.label).font(.system(size: 13, weight: .bold)).foregroundColor(.gray).lineLimit(1)
              Text(e.line).font(.system(size: 14, weight: .bold)).foregroundColor(ink)
                .lineLimit(3).minimumScaleFactor(0.85)
            }
          }
          activity("Passi", e.steps)
          activity("Palestra", e.gym)
          activity("Bici", e.bike)
          Spacer(minLength: 0)
          calendar
        }
      default:
        HStack(spacing: 8) {
          Image(e.bruno).resizable().scaledToFit().frame(width: 124, height: 124)
          VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
              Text(e.stepsNow).font(.system(size: 24, weight: .heavy)).foregroundColor(ink).lineLimit(1)
              Text("passi").font(.system(size: 13, weight: .bold)).foregroundColor(.gray)
              Spacer()
              Text("\(e.days) giorni").font(.system(size: 12, weight: .bold)).foregroundColor(.gray).lineLimit(1)
            }
            Text(e.line).font(.system(size: 14, weight: .bold)).foregroundColor(ink)
              .lineLimit(3).minimumScaleFactor(0.85).padding(.top, 5)
            Spacer(minLength: 4)
            Bar(value: e.fraction, color: e.color)
            Text(e.progress).font(.system(size: 12, weight: .bold)).foregroundColor(ink)
              .lineLimit(1).padding(.top, 5)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      }
    }
    .widgetBackground(Color.white)
  }
}

struct LiveFitnessWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LiveFitnessWidget", provider: DayProvider()) { e in HomeView(e: e) }
      .configurationDisplayName("LiveFitness")
      .description("Il numero dei giorni, Bruno e quanto manca a oggi.")
      .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

// ---------------------------------------------------------------------------
// Lock screen (iOS 16+)
// ---------------------------------------------------------------------------

@available(iOSApplicationExtension 16.0, *)
struct LockView: View {
  @Environment(\.widgetFamily) var family
  let e: DayEntry

  var body: some View {
    switch family {
    case .accessoryCircular:
      Gauge(value: min(max(e.fraction, 0), 1)) { Text("") } currentValueLabel: {
        Text("\(e.days)").font(.system(size: 16, weight: .heavy))
      }
      .gaugeStyle(.accessoryCircularCapacity)
      .widgetBackground(Color.clear)
    case .accessoryInline:
      Text("\(e.days) giorni · \(e.progress)").widgetBackground(Color.clear)
    default:
      VStack(alignment: .leading, spacing: 2) {
        Text("\(e.days) \(e.label)").font(.system(size: 14, weight: .heavy)).lineLimit(1)
        Text(e.progress).font(.system(size: 12)).lineLimit(1)
        ProgressView(value: min(max(e.fraction, 0), 1))
      }
      .widgetBackground(Color.clear)
    }
  }
}

@available(iOSApplicationExtension 16.0, *)
struct LiveFitnessLockWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LiveFitnessLockWidget", provider: DayProvider()) { e in LockView(e: e) }
      .configurationDisplayName("LiveFitness")
      .description("I giorni e quanto manca, sulla schermata di blocco.")
      .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

// ---------------------------------------------------------------------------
// Live Activity in the gym (live_activities plugin: the name must stay)
// ---------------------------------------------------------------------------

struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
  public typealias LiveDeliveryData = ContentState
  public struct ContentState: Codable, Hashable {}
  var id = UUID()
}

extension LiveActivitiesAppAttributes {
  func prefixedKey(_ key: String) -> String { "\(id)_\(key)" }
}

@available(iOSApplicationExtension 16.1, *)
struct GymLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
      let d = UserDefaults(suiteName: group)!
      let gym = d.string(forKey: context.attributes.prefixedKey("gym")) ?? "Palestra"
      let minutes = d.integer(forKey: context.attributes.prefixedKey("minutes"))
      let goal = max(d.integer(forKey: context.attributes.prefixedKey("goal")), 1)
      let line = d.string(forKey: context.attributes.prefixedKey("line")) ?? ""
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(gym).font(.system(size: 15, weight: .bold)).lineLimit(1)
          Spacer()
          Text("\(minutes) di \(goal) min").font(.system(size: 15, weight: .heavy))
        }
        ProgressView(value: min(Double(minutes) / Double(goal), 1)).tint(green)
        Text(line).font(.system(size: 12)).foregroundColor(.gray)
      }
      .padding(14)
      .activityBackgroundTint(Color.white)
    } dynamicIsland: { context in
      let d = UserDefaults(suiteName: group)!
      let minutes = d.integer(forKey: context.attributes.prefixedKey("minutes"))
      let goal = max(d.integer(forKey: context.attributes.prefixedKey("goal")), 1)
      let gym = d.string(forKey: context.attributes.prefixedKey("gym")) ?? "Palestra"
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { Text(gym).font(.system(size: 14, weight: .bold)).lineLimit(1) }
        DynamicIslandExpandedRegion(.trailing) { Text("\(minutes)/\(goal) min").font(.system(size: 14, weight: .heavy)) }
        DynamicIslandExpandedRegion(.bottom) { ProgressView(value: min(Double(minutes) / Double(goal), 1)).tint(green) }
      } compactLeading: {
        Text("\(minutes)").font(.system(size: 14, weight: .heavy)).foregroundColor(green)
      } compactTrailing: {
        Text("min")
      } minimal: {
        Text("\(minutes)").foregroundColor(green)
      }
    }
  }
}

// ---------------------------------------------------------------------------

@main
struct LiveFitnessWidgets: WidgetBundle {
  @WidgetBundleBuilder
  var body: some Widget {
    // the extension targets iOS 16.1, the first with Live Activities
    LiveFitnessWidget()
    LiveFitnessLockWidget()
    GymLiveActivity()
  }
}

extension View {
  /// iOS 17 wants a container background; older versions use a plain background.
  @ViewBuilder func widgetBackground(_ color: Color) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      containerBackground(for: .widget) { color }
    } else {
      background(color)
    }
  }
}
