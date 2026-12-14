import Foundation

public struct ExchangeRatesClient: Sendable {
    public static let dailyRefreshInterval: TimeInterval = 3_600
    public static let authenticatedRefreshInterval: TimeInterval = 3_600

    private typealias LatestSource = @Sendable (Set<String>, String?) async throws -> [String: Quote]
    private typealias HistoricalSource = @Sendable (Set<String>, ClosedRange<String>) async throws -> Observations
    private let latestSources: [LatestSource]
    private let historicalSources: [HistoricalSource]

    public init() {
        self.init(load: { try await URLSession.shared.data(for: $0) })
    }

    init(load: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) {
        let http = RatesHTTP(load: load)
        let open = OpenExchangeRates(http: http)
        let frankfurter = Frankfurter(http: http)
        let ecb = EuropeanCentralBank(http: http)
        latestSources = [
            { _, appID in try await open.latest(appID: appID) },
            { currencies, _ in try await frankfurter.latest(currencies) },
            { currencies, _ in try await ecb.latest(currencies) }
        ]
        historicalSources = [
            { currencies, dates in try await frankfurter.history(currencies, dates: dates) },
            { currencies, dates in try await ecb.history(currencies, dates: dates) }
        ]
    }

    public func latest(currencies: Set<String>, appID: String? = nil) async throws -> [String: Quote] {
        let requested = currencies.subtracting(["USD"])
        guard !requested.isEmpty else { return [:] }
        var quotes: [String: Quote] = [:]
        var lastError: Error?
        for fetch in latestSources {
            let missing = requested.subtracting(quotes.keys)
            guard !missing.isEmpty else { break }
            do {
                quotes.merge(try await fetch(missing, appID)) { current, _ in current }
            } catch {
                try Task.checkCancellation()
                lastError = error
            }
        }
        guard !requested.isDisjoint(with: quotes.keys) else { throw lastError ?? URLError(.resourceUnavailable) }
        return quotes
    }

    public func history(month: Month, currencies: Set<String>, calendar: Calendar = .current) async throws -> [String: [String: Decimal]] {
        let codes = currencies.union(["USD"]).sorted()
        var pairs: Set<RateKey> = []
        for (index, source) in codes.enumerated() {
            for target in codes.dropFirst(index + 1) {
                pairs.insert(RateKey(month: month, source: source, target: target))
            }
        }
        return try await history(month: month, pairs: pairs, calendar: calendar)
    }

    public func history(month: Month, pairs: Set<RateKey>, calendar: Calendar = .current) async throws -> [String: [String: Decimal]] {
        let requested = pairs.filter { $0.month == month && $0.source != $0.target }
        guard !requested.isEmpty else { return [:] }
        let dates = Self.historyDateRange(for: month, calendar: calendar)
        var observations: Observations = [:]
        var lastError: Error?
        for fetch in historicalSources {
            // A cross rate requires both quotes on the same publication day.
            let missing = requested.filter { pair in
                !observations.values.contains { day in
                    (pair.source == "USD" || day[pair.source] != nil) && (pair.target == "USD" || day[pair.target] != nil)
                }
            }
            guard !missing.isEmpty else { break }
            let currencies = Set(missing.flatMap { [$0.source, $0.target] }).subtracting(["USD"])
            do {
                for (day, units) in try await fetch(currencies, dates) {
                    observations[day, default: [:]].merge(units) { current, _ in current }
                }
            } catch {
                try Task.checkCancellation()
                lastError = error
            }
        }
        guard !observations.isEmpty else { throw lastError ?? URLError(.resourceUnavailable) }
        return observations
    }

    static func historyDateRange(for month: Month, calendar: Calendar) -> ClosedRange<String> {
        // Providers expect Gregorian ISO dates, even when the device uses another calendar.
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = calendar.timeZone
        return formatter.string(from: month.start(calendar: calendar))...formatter.string(from: month.end(calendar: calendar))
    }
}

private typealias Observations = [String: [String: Decimal]]

private struct OpenExchangeRates: Sendable {
    private struct Response: Decodable {
        let timestamp: TimeInterval
        let base: String
        let rates: [String: Decimal]
    }

    let http: RatesHTTP

    func latest(appID: String?) async throws -> [String: Quote] {
        guard let appID, !appID.isEmpty else { return [:] }
        var request = URLRequest(url: URL(string: "https://openexchangerates.org/api/latest.json")!)
        request.setValue("Token \(appID)", forHTTPHeaderField: "Authorization")
        let response = try JSONDecoder().decode(Response.self, from: await http.data(for: request))
        guard response.base == "USD" else { throw URLError(.cannotParseResponse) }
        let date = Date(timeIntervalSince1970: response.timestamp)
        return response.rates.filter { $0.value > 0 }.mapValues { Quote($0, date: date) }
    }
}

private struct Frankfurter: Sendable {
    private struct Rate: Decodable {
        let date: String
        let quote: String
        let rate: Decimal
    }

    let http: RatesHTTP

    func latest(_ currencies: Set<String>) async throws -> [String: Quote] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return try await rates(currencies).reduce(into: [:]) { result, row in
            guard let date = formatter.date(from: row.date), row.rate > 0 else { return }
            if result[row.quote]?.date ?? .distantPast <= date {
                result[row.quote] = Quote(row.rate, date: date, isDayOnly: true)
            }
        }
    }

    func history(_ currencies: Set<String>, dates: ClosedRange<String>) async throws -> Observations {
        try await rates(currencies, dates: dates).reduce(into: [:]) { result, row in
            guard row.rate > 0, dates.contains(row.date), currencies.contains(row.quote) else { return }
            result[row.date, default: [:]][row.quote] = row.rate
        }
    }

    private func rates(_ currencies: Set<String>, dates: ClosedRange<String>? = nil) async throws -> [Rate] {
        var components = URLComponents(string: "https://api.frankfurter.dev/v2/rates")!
        var query = [URLQueryItem(name: "base", value: "USD"), URLQueryItem(name: "quotes", value: currencies.sorted().joined(separator: ","))]
        if let dates {
            query += [URLQueryItem(name: "from", value: dates.lowerBound), URLQueryItem(name: "to", value: dates.upperBound)]
        }
        components.queryItems = query
        guard let url = components.url else { throw URLError(.badURL) }
        return try JSONDecoder().decode([Rate].self, from: await http.data(for: URLRequest(url: url)))
    }
}

private struct EuropeanCentralBank: Sendable {
    let http: RatesHTTP

    func latest(_ currencies: Set<String>) async throws -> [String: Quote] {
        let observations = try await history(currencies)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        var quotes: [String: Quote] = [:]
        for day in observations.keys.sorted(by: >) {
            guard let date = formatter.date(from: day), let units = observations[day] else { continue }
            for (code, value) in units where quotes[code] == nil {
                quotes[code] = Quote(value, date: date, isDayOnly: true)
            }
        }
        return quotes
    }

    func history(_ currencies: Set<String>, dates: ClosedRange<String>? = nil) async throws -> Observations {
        let symbols = currencies.union(["USD"]).subtracting(["EUR"]).sorted()
        var components = URLComponents(string: "https://data-api.ecb.europa.eu")!
        components.path = "/service/data/EXR/D.\(symbols.joined(separator: "+")).EUR.SP00.A"
        var query = [URLQueryItem(name: "format", value: "csvdata"), URLQueryItem(name: "detail", value: "dataonly")]
        if let dates {
            query += [URLQueryItem(name: "startPeriod", value: dates.lowerBound), URLQueryItem(name: "endPeriod", value: dates.upperBound)]
        } else {
            query.append(URLQueryItem(name: "lastNObservations", value: "5"))
        }
        components.queryItems = query
        guard let url = components.url else { throw URLError(.badURL) }
        let data = try await http.data(for: URLRequest(url: url))
        let lines = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline)
        let header = lines.first?.split(separator: ",") ?? []
        guard let currencyColumn = header.firstIndex(of: "CURRENCY"),
              let dateColumn = header.firstIndex(of: "TIME_PERIOD"),
              let rateColumn = header.firstIndex(of: "OBS_VALUE") else { throw URLError(.cannotParseResponse) }
        let lastColumn = max(currencyColumn, dateColumn, rateColumn)
        let locale = Locale(identifier: "en_US_POSIX")
        var euroRates: Observations = [:]
        for line in lines.dropFirst() {
            let columns = line.split(separator: ",", omittingEmptySubsequences: false)
            guard columns.count > lastColumn,
                  let rate = Decimal(string: String(columns[rateColumn]), locale: locale), rate > 0 else { continue }
            let day = String(columns[dateColumn])
            guard dates?.contains(day) != false else { continue }
            euroRates[day, default: [:]][String(columns[currencyColumn])] = rate
        }
        var result: Observations = [:]
        for (day, values) in euroRates {
            guard let unitsPerEuroInUSD = values["USD"] else { continue }
            var quotes = values.filter { currencies.contains($0.key) }.mapValues { $0 / unitsPerEuroInUSD }
            if currencies.contains("EUR") { quotes["EUR"] = 1 / unitsPerEuroInUSD }
            if !quotes.isEmpty { result[day] = quotes }
        }
        return result
    }
}

private struct RatesHTTP: Sendable {
    let load: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    func data(for request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 15
        let (data, response) = try await load(request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
