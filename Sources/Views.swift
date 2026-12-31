import SwiftUI
import AVFoundation

struct Orb: View {
    let mode: Mode
    var body: some View {
        TimelineView(.animation) { t in
            Canvas { g, size in
                let time = t.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let speed: Double = mode == .idle ? 0.4 : 2
                let pulse = 1 + (mode == .idle ? 0.02 : 0.08) * sin(time * speed * 4)
                for i in 0..<4 {
                    let start = time * speed * (i % 2 == 0 ? 1 : -1) + Double(i)
                    var p = Path()
                    p.addArc(center: c, radius: (30 + Double(i) * 26) * pulse, startAngle: .radians(start), endAngle: .radians(start + 4.5), clockwise: false)
                    g.stroke(p, with: .color(mode.color.opacity(1 - Double(i) * 0.2)), lineWidth: i == 0 ? 10 : 2)
                }
                for i in 0..<40 {
                    let angle = Double(i) * 2.4 + time * speed * 0.3
                    let r = 50 + Double(i * 37 % 75)
                    g.fill(Path(ellipseIn: CGRect(x: c.x + cos(angle) * r, y: c.y + sin(angle) * r, width: 3, height: 3)), with: .color(mode.color.opacity(0.6)))
                }
            }
        }
        .frame(height: 260)
        .shadow(color: mode.color, radius: 12)
    }
}
struct ContentView: View {
    @State private var j = Jarvis()
    @State private var typed = ""
    @State private var settings = false
    @AppStorage("listenNow") private var listenNow = false
    var body: some View {
        VStack {
            HStack {
                Text("J.A.R.V.I.S.").bold()
                Spacer()
                Text(j.mode.rawValue.uppercased()).foregroundStyle(j.mode.color)
                Button { settings = true } label: { Image(systemName: "gearshape") }
            }
            Button { j.tapMic() } label: { Orb(mode: j.mode) }
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(j.log) { m in
                        Text(m.content)
                            .foregroundStyle(m.role == "user" ? Color.white : Color.cyan)
                            .frame(maxWidth: .infinity, alignment: m.role == "user" ? .trailing : .leading)
                    }
                }
            }.defaultScrollAnchor(.bottom)
            Text(j.voice.partial).foregroundStyle(.mint)
            HStack {
                ForEach(["What's my day?", "Weather", "What's tomorrow?"], id: \.self) { q in
                    Button(q) { Task { await j.send(q) } }.buttonStyle(.bordered)
                }
            }.font(.caption)
            HStack {
                TextField("Type a command", text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { let t = typed; typed = ""; Task { await j.send(t) } }
                Button { j.tapMic() } label: { Image(systemName: j.mode == .listening ? "stop.circle.fill" : "mic.circle.fill").font(.system(size: 44)) }
            }
        }
        .padding()
        .fontDesign(.monospaced)
        .tint(.cyan)
        .background(Color(red: 0.01, green: 0.03, blue: 0.09))
        .sheet(isPresented: $settings) { SettingsView(j: j) }
        .alert("Confirm", isPresented: Binding(get: { j.pending != nil }, set: { _ in })) {
            Button("Allow") { j.answer(true) }
            Button("Cancel", role: .cancel) { j.answer(false) }
        } message: { Text(j.pending ?? "") }
        .onChange(of: listenNow, initial: true) { _, v in if v { listenNow = false; j.listen() } }
    }
}
struct SettingsView: View {
    let j: Jarvis
    @State private var key = Key.load()
    @AppStorage("geminiModel") private var model = "gemini-3.8-flash"
    @AppStorage("voice") private var voice = ""
    @AppStorage("rate") private var rate = 0.5
    @AppStorage("handsFree") private var handsFree = false
    @AppStorage("keepHistory") private var keepHistory = true
    var body: some View {
        Form {
            Section("AI") {
                SecureField("Gemini API key", text: $key).onChange(of: key) { Key.save(key) }
                TextField("Model", text: $model).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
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
