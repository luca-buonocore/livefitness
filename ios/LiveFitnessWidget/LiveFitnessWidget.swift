import ActivityKit
import SwiftUI
import WidgetKit

// The app writes these values through home_widget into the shared app group.
private let group = "group.com.live.livefitness"
private let green = Color(red: 15 / 255, green: 138 / 255, blue: 79 / 255)
private let ink = Color(red: 14 / 255, green: 14 / 255, blue: 14 / 255)

struct DayEntry: TimelineEntry {
  let date: Date
  let days: Int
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
    date: Date(), days: 12, label: "giorni di allenamento", progress: "4.200 di 7.000 passi",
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
private func moodLook(_ mood: String, hour: Double) -> (pose: String, color: Color) {
  switch mood {
  case "festa", "ritorno": return ("bruno-esulta-0", hexColor("0F8A4F"))
  case "carica": return ("bruno-felice-0", hexColor("0F8A4F"))
  case "attesa": return ("bruno-felice-3", hour < 16 ? hexColor("0F8A4F") : hour < 18 ? hexColor("3C9C11") : hexColor("AF9913"))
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

struct DayProvider: TimelineProvider {
  /// The day as the app last wrote it, moved on to [now]: at 16 and 20 the
  /// colour changes, after midnight an undone day becomes a stopped one.
  func read(at now: Date = Date()) -> DayEntry {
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
      steps = ("0 di 7.000", 0)
      gym = ("0 di 40 min", 0)
      bike = ("0 di 20 min", 0)
      // the open day closes as stopped, the days between too
      if let last = days14.popLast() { days14.append(last == "t" ? "x" : last) }
      for i in 0..<gap { days14.append(i == gap - 1 ? "t" : "x") }
      days14 = Array(days14.suffix(14))
    }
    let look = moodLook(mood, hour: hour)
    return DayEntry(
      date: now, days: days,
      label: d?.string(forKey: "label") ?? "giorni di allenamento",
      progress: progress, line: line, fraction: fraction, color: look.color, bruno: look.pose,
      steps: steps, gym: gym, bike: bike, cal: days14)
  }

  func placeholder(in context: Context) -> DayEntry { .placeholder }
  func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(read()) }

  /// Now, then 16:00, 20:00 and midnight for the next two days.
  func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
    let cal = Calendar.current
    let now = Date()
    var dates = [now]
    for dayOffset in 0...2 {
      let base = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: now))!
      for h in [0, 16, 20] {
        if let t = cal.date(byAdding: .hour, value: h, to: base), t > now { dates.append(t) }
      }
    }
    completion(Timeline(entries: dates.map { read(at: $0) }, policy: .atEnd))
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
            Text("\(e.days)").font(.system(size: 44, weight: .heavy)).foregroundColor(ink)
              .minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: 88, alignment: .leading)
            Text(e.label).font(.system(size: 13, weight: .bold)).foregroundColor(.gray)
              .frame(maxWidth: 86, alignment: .leading).lineLimit(2)
            Spacer(minLength: 4)
            Bar(value: e.fraction, color: e.color)
            Text(e.progress).font(.system(size: 12, weight: .bold)).foregroundColor(ink)
              .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 5)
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
            Text("\(e.days) giorni").font(.system(size: 22, weight: .heavy)).foregroundColor(ink).lineLimit(1)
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
