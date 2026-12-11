enum AppBranding {
    static let name = "Aspi"
    static let maker = "Bryl Lim"
    static let bundleIdentifier = "com.bryllim.aspi"
    static let tempDirectoryName = "aspi"
    static let primaryAccentHex = "#FF6A00"
    static let cursorAccentHexes = [
        "#FF6A00",
        "#00BFA6",
        "#248BFF",
        "#E34B9A",
        "#FFC400",
        "#20C46B",
    ]

    static func cursorAccentHex(forSerial serial: Int) -> String {
        let safeSerial = max(1, serial)
        return cursorAccentHexes[(safeSerial - 1) % cursorAccentHexes.count]
    }
}
