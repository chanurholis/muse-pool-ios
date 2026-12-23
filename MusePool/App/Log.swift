import OSLog

/// Loggers per module. Rule: cookie values, tokens and message text are never logged.
enum Log {
    static let subsystem = "id.musepool.app"
    static let pool = Logger(subsystem: subsystem, category: "pool")
    static let web = Logger(subsystem: subsystem, category: "web")
    static let security = Logger(subsystem: subsystem, category: "security")
}
