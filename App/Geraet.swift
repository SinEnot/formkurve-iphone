import AVFoundation
import SwiftUI
import UIKit
import UserNotifications

/// Signaltöne, selbst erzeugt. Musik aus anderen Apps läuft weiter.
@MainActor
final class Sound {
    enum Signal { case done, change }
    private var players: [Signal: AVAudioPlayer] = [:]

    func play(_ signal: Signal) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try players[signal] ?? AVAudioPlayer(data: Sound.wave(signal == .done ? [(660, 0.13), (880, 0.13), (1320, 0.3)] : [(990, 0.16), (990, 0.16)]))
            players[signal] = player
            player.currentTime = 0
            player.play()
            Task {
                try? await Task.sleep(for: .seconds(1))
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        } catch {
            // Ein Tonproblem darf das Training nie stören. Die Vibration kam schon.
        }
    }

    static func wave(_ notes: [(Double, Double)]) -> Data {
        let rate = 22050.0
        var samples: [Int16] = []
        for (frequency, seconds) in notes {
            let count = Int(rate * seconds)
            for n in 0..<count {
                let fade = min(1, Double(n) / 200, Double(count - n) / 1200)
                samples.append(Int16(12000 * fade * sin(2 * Double.pi * frequency * Double(n) / rate)))
            }
        }
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: Array(s.utf8)) }
        func number<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: Array($0)) } }
        let size = UInt32(samples.count * 2)
        text("RIFF"); number(size + 36); text("WAVE"); text("fmt "); number(UInt32(16)); number(UInt16(1)); number(UInt16(1))
        number(UInt32(rate)); number(UInt32(rate) * 2); number(UInt16(2)); number(UInt16(16)); text("data"); number(size)
        for s in samples { number(s) }
        return data
    }
}

/// Mitteilungen bei gesperrtem Bildschirm. Ist die App offen, kommt stattdessen der Ton.
final class Reminders {
    private var center: UNUserNotificationCenter { .current() }
    func askPermission() { center.requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    func clear() { center.removeAllPendingNotificationRequests() }
    func add(at date: Date, title: String, text: String) {
        let seconds = date.timeIntervalSinceNow
        guard seconds > 0.5 else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        content.sound = .default
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
    }
}

/// Das Teilen-Menü von iOS.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

@MainActor func hideKeyboard() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
