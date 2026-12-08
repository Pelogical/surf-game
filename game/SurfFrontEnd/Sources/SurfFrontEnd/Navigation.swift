// Which screen is up, which sheet covers it, and where Back and the SURF button go.
//
// v2 structure: title -> main menu ("the beach") with four doors. Nothing is more than one screen deep from the menu;
// previews, the break picker, odds and pack openings are sheets over the screen you are on. No tab bar.
import Foundation

public enum SurferTab: String, CaseIterable, Codable {
    case character, quiver, style, attributes
    public var label: String {
        switch self {
        case .character: return "CHARACTER"
        case .quiver: return "QUIVER"
        case .style: return "STYLE"
        case .attributes: return "SKILLS"
        }
    }
}

public enum PlayChoice: Equatable {
    case freeSurf
    case career(breakId: String)
}

public enum Screen: Equatable {
    case title
    case menu
    case mySurfer(SurferTab)
    case shop(ShopSection)
    case career
    case profile
    case settings
    /// In the water. The front end only draws the HUD layer: pause, score cards, toasts.
    case surfing(PlayChoice)
    /// The one summary screen Free Surf has, after End Session.
    case sessionEnd(PlayChoice)

    public var inWater: Bool { if case .surfing = self { return true }; return false }

    /// A page reached from the menu (Back returns to it).
    public var isMenuPage: Bool {
        switch self {
        case .mySurfer, .shop, .career, .profile, .settings: return true
        default: return false
        }
    }
}

public enum Sheet: Equatable {
    case breakPicker
    case pause
    case preview(itemId: String)
    case odds(packId: String)
    case packOpening(packId: String, fromStack: Bool)
    case boardCard(boardId: String)
    case compareClasses
}

/// What the app must do to the game when the front end moves.
public enum WaterCommand: Equatable {
    case none
    case start(PlayChoice)
    case pause
    case resume
    case end
}

public struct Navigator: Equatable {
    public private(set) var screen: Screen = .title
    public private(set) var sheet: Sheet?
    /// A session left with the pause menu (My Surfer from Pause): the SURF button resumes it.
    public private(set) var pausedSession: PlayChoice?
    private var history: [Screen] = []

    public init(screen: Screen = .title) { self.screen = screen }

    /// Goes to `next`. Menu screens stack so Back returns; the menu itself clears the stack.
    @discardableResult
    public mutating func open(_ next: Screen) -> WaterCommand {
        sheet = nil
        guard next != screen else { return .none }
        switch next {
        case .menu, .title:
            history = []
        case .surfing, .sessionEnd:
            history = []
        default:
            if screen.isMenuPage { history.append(screen) }
        }
        screen = next
        return .none
    }

    /// Switches within a page (a My Surfer tab, a Shop filter chip) without adding a Back step.
    public mutating func replace(_ next: Screen) {
        sheet = nil
        screen = next
    }

    public mutating func present(_ s: Sheet) { sheet = s }
    public mutating func dismissSheet() { sheet = nil }

    /// Back: closes a sheet first, then pops a screen, landing on the menu at worst. In the water it pauses.
    @discardableResult
    public mutating func back() -> WaterCommand {
        if let s = sheet {
            sheet = nil
            return s == .pause ? .resume : .none
        }
        switch screen {
        case .title, .menu:
            return .none
        case .surfing:
            sheet = .pause
            return .pause
        case .sessionEnd:
            screen = .menu
            history = []
            return .none
        default:
            if pausedSession != nil && history.isEmpty { return resumeWater() }
            screen = history.popLast() ?? .menu
            return .none
        }
    }

    /// Start surfing in `mode` (Free Surf door, Continue Career, Surf Again).
    public mutating func surf(_ mode: PlayChoice) -> WaterCommand {
        pausedSession = nil
        history = []
        sheet = nil
        screen = .surfing(mode)
        return .start(mode)
    }

    /// The SURF button on every menu screen: back into a paused session, else straight into Free Surf.
    public mutating func returnToWater() -> WaterCommand {
        if pausedSession != nil { return resumeWater() }
        return surf(.freeSurf)
    }

    private mutating func resumeWater() -> WaterCommand {
        guard let mode = pausedSession else { return .none }
        pausedSession = nil
        history = []
        sheet = nil
        screen = .surfing(mode)
        return .resume
    }

    /// The pause button in the water.
    public mutating func pause() -> WaterCommand {
        guard screen.inWater, sheet == nil else { return .none }
        sheet = .pause
        return .pause
    }

    public mutating func resume() -> WaterCommand {
        guard screen.inWater, sheet == .pause else { return .none }
        sheet = nil
        return .resume
    }

    /// Leave a paused session for a menu screen (Pause > My Surfer, Settings). The session waits.
    public mutating func leavePaused(to next: Screen) {
        guard case .surfing(let mode) = screen else { return }
        pausedSession = mode
        sheet = nil
        history = []
        screen = next
    }

    /// Pause > End Session: Free Surf shows its summary; Career goes back to the menu.
    public mutating func endSession() -> WaterCommand {
        let mode: PlayChoice
        if case .surfing(let m) = screen { mode = m } else if let m = pausedSession { mode = m } else { return .none }
        pausedSession = nil
        sheet = nil
        history = []
        screen = .sessionEnd(mode)
        return .end
    }

    public var canGoBack: Bool { sheet != nil || !history.isEmpty || pausedSession != nil || !(screen == .menu || screen == .title) }
}
