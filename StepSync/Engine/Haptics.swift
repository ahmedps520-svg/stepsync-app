import UIKit

/// Short knocks in the hand.
@MainActor
enum Haptics {
    static var isOn = true
    private static let strong = UIImpactFeedbackGenerator(style: .rigid)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let pick = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    static func prepare() { [strong, soft, heavy].forEach { $0.prepare() } }
    static func hit(_ j: Judgement) {
        guard isOn else { return }
        if j == .perfect { strong.impactOccurred(intensity: 1) } else { soft.impactOccurred(intensity: j == .great ? 0.9 : 0.6) }
    }
    static func holding() { if isOn { soft.impactOccurred(intensity: 0.35) } }
    /// A heartbeat, when the energy is nearly gone.
    static func beat() { if isOn { heavy.impactOccurred(intensity: 0.6) } }
    static func thump() { if isOn { heavy.impactOccurred(intensity: 1) } }
    static func select() { if isOn { pick.selectionChanged() } }
    static func success() { if isOn { notice.notificationOccurred(.success) } }
    static func failure() { if isOn { notice.notificationOccurred(.error) } }
}
