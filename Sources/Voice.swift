import Speech
import Observation
import AVFoundation
import AudioToolbox

@Observable final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    var partial = ""
    var level = 0.0
    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer()
    private let synth = AVSpeechSynthesizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var timer: Timer?
    private var done: ((String?) -> Void)?
    private var spoken: (() -> Void)?

    func listen(_ done: @escaping (String?) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            AVAudioApplication.requestRecordPermission { ok in
                DispatchQueue.main.async {
                    guard ok, status == .authorized else { done(nil); return }
                    self.done = done
                    do { try self.start() } catch { self.done = nil; done(nil) }
                }
            }
        }
    }
    private func start() throws {
        guard let recognizer, recognizer.isAvailable else { throw fail("Speech unavailable") }
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try s.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try s.setActive(true)
        let r = SFSpeechAudioBufferRecognitionRequest()
        r.shouldReportPartialResults = true
        request = r
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw fail("No microphone") }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { b, _ in
            r.append(b)
            guard let d = b.floatChannelData?[0], b.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(b.frameLength) { sum += abs(d[i]) }
            let v = Double(sum / Float(b.frameLength))
            DispatchQueue.main.async { self.level = self.done == nil ? 0 : min(v * 14, 1) }
        }
        engine.prepare()
        try engine.start()
        AudioServicesPlaySystemSound(1113)
        partial = ""
        wait(6)
        task = recognizer.recognitionTask(with: r) { result, error in
            DispatchQueue.main.async {
                guard self.request === r else { return }
                if let result { self.partial = result.bestTranscription.formattedString; self.wait(1.5) }
                if error != nil || result?.isFinal == true { self.finish() }
            }
        }
    }
    private func wait(_ t: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: t, repeats: false) { _ in self.finish() }
    }
    func finish() {
        guard let done else { return }
        self.done = nil
        timer?.invalidate()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio(); request = nil
        task?.cancel(); task = nil
        AudioServicesPlaySystemSound(1114)
        level = 0
        let text = partial
        partial = ""
        done(text)
    }
    func speak(_ text: String, then: @escaping () -> Void) {
        let d = UserDefaults.standard
        let u = AVSpeechUtterance(string: text)
        let british = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-GB" && $0.gender == .male }.max { $0.quality.rawValue < $1.quality.rawValue }
        u.voice = d.string(forKey: "voice").flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? british ?? AVSpeechSynthesisVoice(language: "en-GB")
        u.pitchMultiplier = 0.92
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        u.rate = Float(d.object(forKey: "rate") as? Double ?? 0.5)
        spoken = then
        synth.delegate = self
        synth.speak(u)
    }
    func stopSpeaking() { spoken = nil; synth.stopSpeaking(at: .immediate) }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async { let f = self.spoken; self.spoken = nil; f?() }
    }
}
