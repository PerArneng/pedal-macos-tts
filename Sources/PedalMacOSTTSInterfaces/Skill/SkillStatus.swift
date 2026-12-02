/// How the installed Claude Code skill compares with the one the app would install now.
public enum SkillStatus: Sendable, Equatable {
    case notInstalled
    case upToDate
    case differs
    case error(String)

    public var title: String {
        switch self {
        case .notInstalled: "Not installed"
        case .upToDate: "Installed, up to date"
        case .differs: "Installed, differs from the bundled version"
        case .error(let message): "Error: \(message)"
        }
    }

    public var isInstalled: Bool {
        self == .upToDate || self == .differs
    }
}
