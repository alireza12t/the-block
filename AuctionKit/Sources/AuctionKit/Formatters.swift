import Foundation

extension Vehicle {
    /// "2018 Hyundai Elantra". The one place a car's name is built, so every screen says it the same way.
    public var name: String {
        "\(year.formatted(.number.grouping(.never))) \(make) \(model)"
    }

    /// "2018 Hyundai Elantra GL", or the plain name when the car has no trim.
    public var nameWithTrim: String {
        trim.isEmpty ? name : "\(name) \(trim)"
    }
}

/// Canadian provinces and territories, so lists can show "ON" and VoiceOver can say "Ontario".
public enum Province {
    private static let namesByCode: [String: String] = [
        "AB": "Alberta", "BC": "British Columbia", "MB": "Manitoba", "NB": "New Brunswick",
        "NL": "Newfoundland and Labrador", "NS": "Nova Scotia", "NT": "Northwest Territories",
        "NU": "Nunavut", "ON": "Ontario", "PE": "Prince Edward Island", "QC": "Quebec",
        "SK": "Saskatchewan", "YT": "Yukon"
    ]

    /// "ON" to "Ontario". Nil for an unknown code.
    public static func fullName(forCode code: String) -> String? {
        namesByCode[code.uppercased()]
    }

    /// "Ontario" to "ON". Nil for an unknown name.
    public static func code(forName name: String) -> String? {
        let wanted = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return namesByCode.first {
            $0.value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == wanted
        }?.key
    }

    /// The short code for a province given as a full name or already as a code. Falls back to the input.
    public static func shortCode(_ nameOrCode: String) -> String {
        if fullName(forCode: nameOrCode) != nil { return nameOrCode.uppercased() }
        return code(forName: nameOrCode) ?? nameOrCode
    }

    /// The full name for a province given as a code or already as a name. Falls back to the input.
    public static func spokenName(_ nameOrCode: String) -> String {
        fullName(forCode: nameOrCode) ?? nameOrCode
    }
}

/// Pure display formatting. Everything takes a locale so tests are not tied to the machine.
public enum AuctionFormat {
    /// Whole Canadian dollars with the narrow `$` symbol: "$34,000" in English, "34 000 $" in French Canada.
    public static func price(_ amount: Int, locale: Locale = .current) -> String {
        amount.formatted(
            .currency(code: "CAD")
                .presentation(.narrow)
                .precision(.fractionLength(0))
                .locale(locale)
        )
    }

    /// "246,033 km", grouped by locale.
    public static func kilometres(_ km: Int, locale: Locale = .current) -> String {
        "\(km.formatted(.number.grouping(.automatic).locale(locale))) km"
    }

    /// Compact form for dense rows: "246k km". Under 1,000 km it stays exact.
    public static func kilometresShort(_ km: Int) -> String {
        guard km >= 1_000 else { return "\(km) km" }
        return "\((km + 500) / 1_000)k km"
    }

    /// "Below average (2.0 of 5)".
    public static func gradeText(_ grade: Double) -> String {
        "\(GradeBand(grade: grade).rawValue) (\(gradeNumber(grade)) of 5)"
    }

    /// "2.0 Below avg" for the Compact view.
    public static func gradeShort(_ grade: Double) -> String {
        "\(gradeNumber(grade)) \(GradeBand(grade: grade).shortName)"
    }

    /// The grade as the data writes it, always one decimal: "4.0", "3.8".
    public static func gradeNumber(_ grade: Double) -> String {
        // Truncate, never round, so 3.95 (Average) can't print as "4.0" (Good).
        String(format: "%.1f", ((grade * 10) + 1e-9).rounded(.down) / 10)
    }
}

extension GradeBand {
    /// Short word for the Compact view.
    public var shortName: String {
        switch self {
        case .belowAverage: "Below avg"
        default: rawValue
        }
    }
}
