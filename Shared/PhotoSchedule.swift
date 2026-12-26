import Foundation

nonisolated struct PhotoSchedule {
    let calendar: Calendar

    init(timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    /// `now`, then the start of each following day.
    func days(from now: Date, count: Int) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return [now] + (1..<max(count, 1)).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    func dayText(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func date(fromDay day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    func pick(on date: Date, in photos: [WidgetPhoto]) -> WidgetPhoto? {
        guard !photos.isEmpty else { return nil }
        let today = dayText(date)
        let onThisDay = photos
            .filter { photo in
                guard let day = photo.day else { return false }
                return day.suffix(6) == today.suffix(6) && day < today
            }
            .sorted { ($0.day ?? "", $0.id) < ($1.day ?? "", $1.id) }
        if !onThisDay.isEmpty {
            return onThisDay[calendar.component(.year, from: date) % onThisDay.count]
        }
        // The end of a Notion id is random, so photos added together do not show in a row.
        let shuffled = photos.sorted { ($0.id.suffix(12), $0.id) < ($1.id.suffix(12), $1.id) }
        return shuffled[dayNumber(date) % shuffled.count]
    }

    private func dayNumber(_ date: Date) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return max(0, Int((utc.date(from: parts) ?? date).timeIntervalSince1970 / 86_400))
    }
}
