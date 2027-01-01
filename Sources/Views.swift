import SwiftUI
import AVFoundation

struct Orb: View {
    let mode: Mode
    let level: Double
    var body: some View {
        TimelineView(.animation) { t in
            Canvas { g, size in
                let time: Double = t.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let speed: Double = mode == .idle ? 0.35 : 1.6
                let color: Color = mode.color
                let beat: Double = mode == .speaking ? abs(sin(time * 9)) : level
                let core: Double = 62 + 30 * beat + 4 * sin(time * 2)
                let glow = Gradient(colors: [.white, color, color.opacity(0)])
                g.fill(circle(c, core), with: .radialGradient(glow, center: c, startRadius: 0, endRadius: core))
                let rings: [(r: Double, w: Double, dash: [CGFloat], dir: Double)] = [(60, 10, [22, 8], 1), (78, 2, [2, 6], -0.6), (95, 5, [90, 30, 20, 30], 0.4), (108, 1, [1, 9], -0.2)]
                for ring in rings {
                    var layer = g
                    layer.translateBy(x: c.x, y: c.y)
                    layer.rotate(by: .radians(time * speed * ring.dir))
                    layer.stroke(circle(.zero, ring.r), with: .color(color.opacity(0.85)), style: StrokeStyle(lineWidth: ring.w, dash: ring.dash))
                }
                for i in 0..<60 {
                    let a: Double = Double(i) / 60 * Double.pi * 2
                    let outer: Double = 120 + beat * 20 * abs(sin(Double(i) * 1.7 + time * 6))
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + cos(a) * 115, y: c.y + sin(a) * 115))
                    p.addLine(to: CGPoint(x: c.x + cos(a) * outer, y: c.y + sin(a) * outer))
                    g.stroke(p, with: .color(color.opacity(0.6)), lineWidth: 2)
                }
            }
        }
        .frame(height: 290)
        .shadow(color: mode.color, radius: 10)
    }
    private func circle(_ c: CGPoint, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }
}
struct ContentView: View {
    @State private var j = Jarvis()
    @State private var typed = ""
    @State private var settings = false
    @AppStorage("listenNow") private var listenNow = false
    @State private var booted = false
    var body: some View {
        VStack(spacing: 10) {
            header
            Button { j.tapMic() } label: { Orb(mode: j.mode, level: j.voice.level) }
            Text(j.voice.partial.isEmpty ? j.mode.rawValue.uppercased() : j.voice.partial)
                .tracking(3).foregroundStyle(j.mode.color)
            history
            chips
            input
        }
        .padding()
        .fontDesign(.monospaced)
        .tint(.cyan)
        .background(Backdrop())
        .sheet(isPresented: $settings) { SettingsView(j: j) }
        .alert("Confirm", isPresented: Binding(get: { j.pending != nil }, set: { _ in })) {
            Button("Allow") { j.answer(true) }
            Button("Cancel", role: .cancel) { j.answer(false) }
        } message: { Text(j.pending ?? "") }
        .onChange(of: listenNow, initial: true) { _, v in
            if v {
                booted = true
                listenNow = false
                j.greet("Yes, master?", thenListen: true)
            } else if !booted {
                booted = true
                j.greet("Systems online. Welcome back, master.")
            }
        }
    }
    private var header: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("J.A.R.V.I.S.").font(.title2.bold()).foregroundStyle(.cyan).shadow(color: .cyan, radius: 8)
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    Text(t.date.formatted(date: .abbreviated, time: .standard))
                }.font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Text("PWR \(battery)%").font(.caption2).foregroundStyle(.cyan)
            Button { settings = true } label: { Image(systemName: "gearshape.fill") }
        }
    }
    private var battery: Int {
        UIDevice.current.isBatteryMonitoringEnabled = true
        return max(0, Int(UIDevice.current.batteryLevel * 100))
    }
    private var history: some View {
        ScrollView {
            LazyVStack(spacing: 8) { ForEach(j.log) { m in bubble(m) } }
        }.defaultScrollAnchor(.bottom)
    }
    private func bubble(_ m: Msg) -> some View {
        let mine = m.role == "user"
        let color: Color = mine ? .white : .cyan
        return Text(m.content)
            .font(.callout)
            .padding(10)
            .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(0.35)))
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(["What's my day?", "Weather", "What's tomorrow?", "Open YouTube"], id: \.self) { q in
                    Button(q) { Task { await j.send(q) } }
                        .font(.caption)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .overlay(Capsule().stroke(Color.cyan.opacity(0.6)))
                }
            }
        }
    }
    private var input: some View {
        HStack {
            TextField("Type a command", text: $typed)
                .textFieldStyle(.roundedBorder)
                .onSubmit { let t = typed; typed = ""; Task { await j.send(t) } }
            Button { j.tapMic() } label: { Image(systemName: j.mode == .listening ? "stop.circle.fill" : "mic.circle.fill").font(.system(size: 48)) }
        }
    }
}
struct SettingsView: View {
    let j: Jarvis
    @AppStorage("voice") private var voice = ""
    @AppStorage("rate") private var rate = 0.5
    @AppStorage("handsFree") private var handsFree = false
    @AppStorage("keepHistory") private var keepHistory = true
    var body: some View {
        Form {
            Section("Voice and speed") {
                Picker("Voice", selection: $voice) {
                    Text("British default").tag("")
                    ForEach(AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }, id: \.identifier) {
                        Text("\($0.name) \($0.language)").tag($0.identifier)
                    }
                }
                Slider(value: $rate, in: 0.35...0.65)
                Toggle("Hands-free conversation", isOn: $handsFree)
            }
            Section("Memory") {
                Toggle("Save history and memories", isOn: $keepHistory)
                Button("Clear everything", role: .destructive) { j.clear() }
            }
            Button("iOS permissions") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
        }
    }
}
