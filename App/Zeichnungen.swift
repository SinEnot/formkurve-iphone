import SwiftUI

/// Vorder- und Rückansicht. levels: Muskel -> 0 bis 1
struct BodyMap: View {
    @Environment(AppModel.self) private var model
    let levels: [String: Double]

    private static let limbs: [[Double]] = [[26, 50, 16, 20, 15], [23, 68, 13, 34, 8], [17, 96, 11, 34, 10], [12, 118, 8, 13, 10], [40, 133, 20, 62, 4], [38, 184, 14, 52, 1], [36, 213, 14, 8, -8]]

    var body: some View {
        let parts = model.inhalt.body
        Canvas { context, size in
            let scale = min(size.width / 205, size.height / 222)
            context.translateBy(x: (size.width - 205 * scale) / 2, y: (size.height - 222 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            for back in [false, true] {
                var c = context
                c.translateBy(x: back ? 105 : 0, y: 0)
                draw(c, parts.filter { $0.back == back })
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ c: GraphicsContext, _ muscles: [BodyPart]) {
        let skin = GraphicsContext.Shading.color(Color(.systemGray5)), rest = GraphicsContext.Shading.color(Color(.systemGray3))
        c.fill(Path(ellipseIn: CGRect(x: 41, y: 5, width: 18, height: 24)), with: skin)
        c.fill(Path(roundedRect: CGRect(x: 45, y: 24, width: 10, height: 16), cornerRadius: 4), with: skin)
        var torso = Path()
        torso.move(to: CGPoint(x: 26, y: 41))
        torso.addCurve(to: CGPoint(x: 74, y: 41), control1: CGPoint(x: 36, y: 37), control2: CGPoint(x: 64, y: 37))
        for p in [(68.0, 78.0), (69.0, 110.0), (31.0, 110.0), (32.0, 78.0)] { torso.addLine(to: CGPoint(x: p.0, y: p.1)) }
        torso.closeSubpath()
        c.fill(torso, with: skin)
        for mirror in [false, true] {
            var side = c
            if mirror { side.translateBy(x: 100, y: 0); side.scaleBy(x: -1, y: 1) }
            for p in BodyMap.limbs { ellipse(side, p, skin) }
            for m in muscles {
                let level = clamp(levels[m.muscle] ?? 0, 0, 1)
                for p in m.parts {
                    ellipse(side, p, rest)
                    if level > 0 { ellipse(side, p, .color(Color.accentColor.opacity(0.25 + 0.75 * level))) }
                }
            }
        }
    }

    private func ellipse(_ c: GraphicsContext, _ p: [Double], _ shading: GraphicsContext.Shading) {
        var c = c
        c.translateBy(x: p[0], y: p[1])
        c.rotate(by: .degrees(p[4]))
        c.fill(Path(ellipseIn: CGRect(x: -p[2] / 2, y: -p[3] / 2, width: p[2], height: p[3])), with: shading)
    }
}

/// Strichfigur, die zwischen Start- und Endposition wechselt.
struct Movement: View {
    @Environment(AppModel.self) private var model
    let exercise: Exercise

    var body: some View {
        if let figure = Figure(exercise, model.inhalt.poses) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { time in
                Canvas { context, size in
                    let phase = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 3.2
                    figure.draw(context, size, 0.5 - 0.5 * cos(phase * 2 * .pi))
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct Figure {
    typealias Joints = [String: CGPoint]
    let props: Set<String>
    let anchor: String
    let a: [Double], b: [Double], second: [[Double]]

    init?(_ e: Exercise, _ poses: [Pose]) {
        guard let pose = poses.first(where: { $0.id == e.pattern }) ?? poses.first(where: { $0.id == "squat" }) else { return nil }
        let plain = ["squat", "ohp", "curl", "row", "hinge", "shrug", "raise", "lunge", "stepup", "bench"].contains(pose.id)
        let loads = ["barbell", "dumbbell", "weight_shoulder"]
        var props = pose.props.split(separator: " ").map(String.init)
        switch e.equipment {
        case "dumbbell", "kettlebell": props = props.map { ["barbell", "weight_shoulder"].contains($0) ? "dumbbell" : $0 }
        case "bodyweight", "bar": if plain { props.removeAll { loads.contains($0) || $0 == "weight" } }
        case "band": if plain { props = props.map { loads.contains($0) ? "band" : $0 } }
        case "cable": if plain { props = props.map { ["barbell", "dumbbell"].contains($0) ? "cable_low" : $0 } }
        default: break
        }
        self.props = Set(props)
        (anchor, a, b, second) = (pose.anchor, pose.a, pose.b, pose.second)
    }

    private func go(_ p: CGPoint, _ angle: Double, _ length: Double) -> CGPoint {
        CGPoint(x: p.x + cos(angle * .pi / 180) * length, y: p.y + sin(angle * .pi / 180) * length)
    }

    /// Gelenke, y zeigt nach oben.
    func joints(_ t: Double) -> Joints {
        let m = zip(a, b).map { x, y -> Double in
            let turn = (y - x + 180).truncatingRemainder(dividingBy: 360)
            return x + ((turn < 0 ? turn + 360 : turn) - 180) * t
        }
        var j: Joints = ["hip": .zero]
        let hip = CGPoint.zero
        let shoulder = go(hip, m[0], 48 + (props.contains("shrug") ? 6 * t : 0))
        j["shoulder"] = shoulder
        j["head"] = go(go(hip, m[0], 48), m[0] + (props.contains("nod") ? 18 * t : 0), 20)
        let knee = go(hip, m[1], 40), ankle = go(knee, m[2], 40)
        j["knee"] = knee
        j["ankle"] = ankle
        j["toe"] = go(ankle, m[2] + 90 - (props.contains("heel") ? 35 * t : 0), 12)
        let elbow = go(shoulder, m[3], 27), hand = go(elbow, m[4], 26)
        j["elbow"] = elbow
        j["hand"] = hand
        var dx = 0.0, dy = 0.0
        if anchor == "foot" {
            let low = props.contains("step") ? ankle.y - 14 : j.filter { $0.key != "head" }.map(\.value.y).min() ?? 0
            (dx, dy) = (-ankle.x, -low)
        } else if anchor == "hand" {
            (dx, dy) = (-hand.x, (props.contains("topbar") ? 140 : 48) - hand.y)
        } else {
            dy = props.contains("bench") || props.contains("seat") ? 38 : 6
        }
        return j.mapValues { CGPoint(x: $0.x + dx, y: $0.y + dy) }
    }

    func draw(_ c: GraphicsContext, _ size: CGSize, _ t: Double) {
        let both = Array(joints(0).values) + Array(joints(1).values)
        let left = (both.map(\.x).min() ?? 0) - 24, right = (both.map(\.x).max() ?? 0) + 24
        let top = max((both.map(\.y).max() ?? 0) + 18, 120)
        let scale = min(size.width / (right - left), (size.height - 14) / top)
        let ox = size.width / 2 - (left + right) / 2 * scale, oy = size.height - 10
        func at(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy - p.y * scale) }
        func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: Double) {
            var path = Path()
            path.move(to: at(a))
            path.addLine(to: at(b))
            c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * scale, lineCap: .round))
        }
        func disc(_ p: CGPoint, _ radius: Double) {
            let q = at(p), r = radius * scale
            let circle = Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r))
            c.fill(circle, with: .color(Color(.secondarySystemGroupedBackground)))
            c.stroke(circle, with: .color(.blue), style: StrokeStyle(lineWidth: 3 * scale))
        }
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

        let j = joints(t), grey = Color(.systemGray3)
        guard let hip = j["hip"], let hand = j["hand"], let shoulder = j["shoulder"], let ankle = j["ankle"], let knee = j["knee"], let toe = j["toe"],
              let elbow = j["elbow"], let head = j["head"] else { return }
        line(point(left + 4, 0), point(right - 4, 0), grey, 2)
        if props.contains("bench") {
            line(point(hip.x - 56, 30), point(hip.x + 50, 30), grey, 7)
            line(point(hip.x - 40, 28), point(hip.x - 40, 2), grey, 4)
            line(point(hip.x + 36, 28), point(hip.x + 36, 2), grey, 4)
        }
        if props.contains("seat") {
            line(point(hip.x - 14, 30), point(hip.x + 26, 30), grey, 7)
            line(point(hip.x + 4, 28), point(hip.x + 4, 2), grey, 4)
        }
        if props.contains("topbar") { line(point(hand.x - 26, hand.y), point(hand.x + 26, hand.y), .secondary, 5) }
        if props.contains("bars") {
            line(point(hand.x - 24, hand.y - 2), point(hand.x + 24, hand.y - 2), grey, 6)
            line(point(hand.x, hand.y - 4), point(hand.x, 2), grey, 4)
        }
        if props.contains("wall") { line(point(hip.x - 9, 2), point(hip.x - 9, 104), grey, 5) }
        if props.contains("step") { line(point(ankle.x - 14, 7), point(ankle.x + 20, 7), grey, 13) }
        let ropes: [String: CGPoint] = ["cable": point(right - 6, 62), "cable_back": point(left + 6, shoulder.y), "cable_top": point(hand.x + 14, top - 4),
                                        "cable_low": point(right - 8, 6), "band": point(ankle.x, 1)]
        for (name, end) in ropes where props.contains(name) { line(hand, end, .blue, 2) }
        if second.count == 2 {
            var start = hip
            for (x, y) in zip(second[0], second[1]) {
                let end = go(start, x + (y - x) * t, 40)
                line(start, end, .secondary, 6)
                start = end
            }
        }
        line(hip, knee, .primary, 7)
        line(knee, ankle, .primary, 7)
        line(ankle, toe, .primary, 7)
        line(hip, shoulder, .primary, 9)
        line(shoulder, elbow, .accentColor, 6)
        line(elbow, hand, .accentColor, 6)
        let h = at(head), r = 9.5 * scale
        c.fill(Path(ellipseIn: CGRect(x: h.x - r, y: h.y - r, width: 2 * r, height: 2 * r)), with: .color(.primary))
        if props.contains("barbell") { disc(hand, 13) }
        if props.contains("dumbbell") || props.contains("weight") { disc(hand, 7) }
        if props.contains("weight_shoulder") { disc(point(shoulder.x - 4, shoulder.y + 2), 13) }
        if props.contains("weight_hip") { disc(point(hip.x, hip.y + 8), 12) }
        if props.contains("weight_foot") { disc(ankle, 7) }
        if props.contains("sled") { line(point(ankle.x + 3, ankle.y - 16), point(ankle.x + 14, ankle.y + 18), .blue, 5) }
    }
}
