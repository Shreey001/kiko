import Foundation

/// Seasons, festivals and times of day.
enum Season { case spring, summer, autumn, winter }

enum Festival { case christmasSeason, christmas, newYearsEve, newYear, thanksgiving, redPandaDay }

enum Moments {
    static func season(_ d: Date = Date()) -> Season {
        switch Calendar.current.component(.month, from: d) {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }

    /// Today's festival, if any. Thanksgiving is the US one (4th Thursday of November);
    /// International Red Panda Day is the 3rd Saturday of September.
    static func festival(_ d: Date = Date()) -> Festival? {
        let cal = Calendar.current
        let m = cal.component(.month, from: d), day = cal.component(.day, from: d)
        let wd = cal.component(.weekday, from: d)               // 1 = Sunday … 7 = Saturday
        let nth = (day - 1) / 7 + 1                              // which occurrence of this weekday in the month
        if m == 12 && (day == 24 || day == 25 || day == 26) { return .christmas }
        if m == 12 && day == 31 { return .newYearsEve }
        if m == 1 && day == 1 { return .newYear }
        if m == 12 && day >= 1 && day < 24 { return .christmasSeason }
        if m == 11 && wd == 5 && nth == 4 { return .thanksgiving }
        if m == 9 && wd == 7 && nth == 3 { return .redPandaDay }
        return nil
    }

    static func greeting(for f: Festival) -> String {
        switch f {
        case .christmasSeason: return ["it's almost christmas! 🎄", "i love december ✨", "is it snowing yet? ❄️"].randomElement()!
        case .christmas: return ["merry christmas! 🎄🎁", "i got you a bamboo leaf 🎁"].randomElement()!
        case .newYearsEve: return ["last day of the year! 🎉", "ready for midnight? 🎆"].randomElement()!
        case .newYear: return ["happy new year! 🎉", "new year, new bamboo! 🎋"].randomElement()!
        case .thanksgiving: return ["happy thanksgiving! 🦃", "i'm thankful for you 🧡"].randomElement()!
        case .redPandaDay: return ["it's international red panda day! 🧡", "today is OUR day! 🧡"].randomElement()!
        }
    }

    /// A once-per-part-of-day hello, or nil if there's nothing new to say.
    static func timeGreeting(hour: Int) -> (key: String, text: String)? {
        switch hour {
        case 5..<11: return ("morning", ["good morning! ☀️", "morning! sleep well? ☀️", "rise and shine! ☀️"].randomElement()!)
        case 12..<14: return ("lunch", ["lunch time? 🍜", "i'm having bamboo for lunch. you? 🍜"].randomElement()!)
        case 18..<21: return ("evening", ["good evening! 🌆", "long day? you did great 🌙"].randomElement()!)
        case 23, 0, 1, 2: return ("late", ["it's late… bed soon? 🌙", "*yawn* still working? 🌙"].randomElement()!)
        default: return nil
        }
    }
}
