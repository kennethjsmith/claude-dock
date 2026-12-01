import CoreGraphics

/// Gesture and animation state for the peek tabs: which tab the mouse is over, a drag or two-finger
/// swipe in progress, and tabs springing back or sliding off the edge. It's all plain time math, so
/// the view (drawing) and the controller (window size, hit-testing) always agree.
struct PeekMotion: Equatable {
    struct Release: Equatable {
        var from: CGFloat   // offset when it was let go
        var at: Double      // when it was let go
        var out: Bool       // true: slide off the edge, close the gap, dismiss; false: spring back
    }

    var hoverID: String?
    var hoverAt: Double = 0
    var overClose = false      // the mouse is on the hovered tab's ×
    var leftID: String?        // the tab the mouse just left, easing back into its sway
    var leftAt: Double = 0
    var dragID: String?
    var dragX: CGFloat = 0
    var releases: [String: Release] = [:]

    static let ease = 0.18, slide = 0.2, collapse = 0.16

    /// Draw at 60 fps while something is moving under the user's hand, 24 otherwise.
    var fast: Bool { hoverID != nil || dragID != nil || !releases.isEmpty }

    mutating func hover(_ id: String?, _ t: Double) {
        guard id != hoverID else { return }
        if let old = hoverID {
            leftID = old
            leftAt = t
        }
        hoverID = id
        hoverAt = t
        if id == nil { overClose = false }
    }

    /// 1 = normal sway, 0 = held fully out (hovered, grabbed or leaving), eased in between.
    func swayWeight(_ id: String, _ t: Double) -> CGFloat {
        if dragID == id || releases[id] != nil { return 0 }
        if hoverID == id { return 1 - smoothstep((t - hoverAt) / Self.ease) }
        if leftID == id { return smoothstep((t - leftAt) / Self.ease) }
        return 1
    }

    func closeAlpha(_ id: String, _ t: Double) -> Double {
        guard hoverID == id, dragID != id, releases[id] == nil else { return 0 }
        return Double(smoothstep((t - hoverAt) / Self.ease))
    }

    /// Sideways offset from the drag, or from the spring-back / slide-out after letting go.
    func offset(_ id: String, _ t: Double, width: CGFloat) -> CGFloat {
        if dragID == id { return dragX }
        guard let r = releases[id] else { return 0 }
        let p = smoothstep((t - r.at) / Self.slide)
        return r.out ? r.from + (-(width + 30) - r.from) * p : r.from * (1 - p)
    }

    /// 1 = full slot; a dismissed tab's slot shrinks to 0 after it has slid away, so the others close up.
    func heightFactor(_ id: String, _ t: Double) -> CGFloat {
        guard let r = releases[id], r.out else { return 1 }
        return 1 - smoothstep((t - r.at - Self.slide) / Self.collapse)
    }

    func opacity(_ id: String, _ t: Double) -> Double {
        guard let r = releases[id], r.out else { return 1 }
        return 1 - 0.7 * Double(smoothstep((t - r.at) / Self.slide))
    }

    /// Releases whose animation has run its course.
    func finished(_ t: Double) -> (out: [String], back: [String]) {
        var out: [String] = [], back: [String] = []
        for (id, r) in releases {
            if r.out, t - r.at >= Self.slide + Self.collapse { out.append(id) }
            if !r.out, t - r.at >= Self.slide { back.append(id) }
        }
        return (out, back)
    }
}

func smoothstep(_ x: Double) -> CGFloat {
    let p = min(1, max(0, x))
    return CGFloat(p * p * (3 - 2 * p))
}
