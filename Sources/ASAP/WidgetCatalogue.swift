import Foundation

/// Ready-made widgets: one request each, to a service that needs no key. Adding one makes an ordinary `WebWidget`.
struct CatalogueWidget: Identifiable {
    enum Category: String, CaseIterable { case crypto = "Crypto", weather = "Weather", currency = "Currency", developer = "Developer" }

    let id: String
    let name: String
    let summary: String
    let category: Category
    let symbol: String
    let link: String
    var number: [String]?
    var list: [String]?

    private static func coin(_ id: String, _ name: String, _ symbol: String) -> CatalogueWidget {
        CatalogueWidget(id: id, name: name, summary: "Price in US dollars over 24 hours", category: .crypto, symbol: symbol,
                        link: "https://api.coingecko.com/api/v3/coins/\(id)/market_chart?vs_currency=usd&days=1", list: ["prices", "*", "1"])
    }

    private static func temperature(_ city: String, _ latitude: Double, _ longitude: Double) -> CatalogueWidget {
        CatalogueWidget(id: "temperature-\(city)", name: "\(city) temperature", summary: "Now, in °C, with today’s curve", category: .weather, symbol: "thermometer.medium",
                        link: "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&hourly=temperature_2m&current=temperature_2m&forecast_days=1",
                        number: ["current", "temperature_2m"], list: ["hourly", "temperature_2m", "*"])
    }

    private static func air(_ city: String, _ latitude: Double, _ longitude: Double) -> CatalogueWidget {
        CatalogueWidget(id: "air-\(city)", name: "\(city) air quality", summary: "US air quality index, with today’s curve", category: .weather, symbol: "aqi.medium",
                        link: "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=\(latitude)&longitude=\(longitude)&current=us_aqi&hourly=us_aqi&forecast_days=1",
                        number: ["current", "us_aqi"], list: ["hourly", "us_aqi", "*"])
    }

    private static func rate(_ from: String, _ symbol: String) -> CatalogueWidget {
        CatalogueWidget(id: "rate-\(from)", name: "\(from) to INR", summary: "Today’s exchange rate in rupees", category: .currency, symbol: symbol,
                        link: "https://open.er-api.com/v6/latest/\(from)", number: ["rates", "INR"])
    }

    private static func downloads(_ package: String) -> CatalogueWidget {
        CatalogueWidget(id: "npm-\(package)", name: "\(package) downloads", summary: "npm downloads per day, last month", category: .developer, symbol: "shippingbox",
                        link: "https://api.npmjs.org/downloads/range/last-month/\(package)", list: ["downloads", "*", "downloads"])
    }

    private static func stars(_ repository: String, _ name: String) -> CatalogueWidget {
        CatalogueWidget(id: "stars-\(repository)", name: "\(name) stars", summary: "GitHub stars of \(repository)", category: .developer, symbol: "star",
                        link: "https://api.github.com/repos/\(repository)", number: ["stargazers_count"])
    }

    static let all: [CatalogueWidget] = [
        coin("bitcoin", "Bitcoin", "bitcoinsign.circle"), coin("ethereum", "Ethereum", "diamond"), coin("solana", "Solana", "circle.hexagongrid"),
        temperature("Mumbai", 19.07, 72.88), temperature("Delhi", 28.61, 77.21), temperature("Bengaluru", 12.97, 77.59),
        temperature("London", 51.51, -0.13), temperature("New York", 40.71, -74.01),
        air("Delhi", 28.61, 77.21), air("Mumbai", 19.07, 72.88),
        rate("USD", "dollarsign.circle"), rate("EUR", "eurosign.circle"), rate("GBP", "sterlingsign.circle"),
        downloads("react"), downloads("next"), stars("swiftlang/swift", "Swift"), stars("torvalds/linux", "Linux"),
    ]

    /// Every word typed has to be in the name, the summary or the category.
    func matches(_ query: String, in category: Category?) -> Bool {
        (category == nil || category == self.category)
            && query.split(separator: " ").allSatisfy { "\(name) \(summary) \(self.category.rawValue)".localizedStandardContains($0) }
    }
}
