import Foundation

enum StarterChoices {
    private struct Item {
        let number: Int
        let key: String
        let name: String
        let emoji: String?

        init(_ number: Int, _ key: String, _ name: String, _ emoji: String? = nil) {
            self.number = number
            self.key = key
            self.name = name
            self.emoji = emoji
        }

        var id: UUID { UUID(uuidString: "00000000-0000-4000-8000-" + String(format: "%012d", number))! }

        func entry(_ kind: Choice.Kind, parent: UUID? = nil, operationType: OperationType = .expense) -> (UUID, Revision<Choice>) {
            let choice = Choice(id: id, kind: kind, parent: parent, name: name, localizationKey: "choice.\(key)",
                                emoji: emoji, operationType: operationType)
            return (id, Revision(choice, timestamp: .distantPast, token: ""))
        }
    }

    private static let cash = Item(9, "cash", "Cash")
    static var cashID: UUID { cash.id }

    static let current: [UUID: Revision<Choice>] = {
        let categories: [(Item, [Item])] = [
            (Item(1, "food", "Food", "🍜"), [
                Item(6, "groceries", "Groceries", "🥦"), Item(100, "fast_food", "Fast Food", "🍔"),
                Item(101, "restaurants", "Restaurants", "🍽️"), Item(102, "coffee", "Coffee", "☕️")
            ]),
            (Item(2, "transport", "Transport", "🚗"), [
                Item(110, "taxi", "Taxi", "🚕"), Item(111, "train", "Train", "🚆"),
                Item(112, "flights", "Flights", "✈️"), Item(113, "subway", "Subway", "🚇"), Item(114, "bus", "Bus", "🚌")
            ]),
            (Item(20, "clothing", "Clothing", "👔"), [
                Item(120, "shoes", "Shoes", "👟"), Item(121, "underwear", "Underwear", "🩲"), Item(122, "other", "Other", "📦")
            ]),
            (Item(21, "housing", "Housing", "🏠"), [
                Item(130, "utilities", "Utilities", "💡"), Item(131, "rent", "Rent", "🔑")
            ]),
            (Item(22, "mobile_internet", "Mobile & Internet", "📡"), [
                Item(140, "mobile_plan", "Mobile Plan", "📱"), Item(141, "internet", "Internet", "🌐"), Item(142, "other", "Other", "📦")
            ]),
            (Item(23, "electronics", "Electronics", "💻"), [
                Item(150, "devices", "Devices", "📱"), Item(151, "accessories", "Accessories", "🔌"), Item(152, "repairs", "Repairs", "🛠️")
            ]),
            (Item(24, "housekeeping", "Housekeeping", "🧼"), [
                Item(160, "cleaning_supplies", "Cleaning Supplies", "🧽"), Item(161, "household_supplies", "Household Supplies", "🧻"),
                Item(162, "cleaning_services", "Cleaning Services", "🧹")
            ]),
            (Item(25, "subscriptions", "Subscriptions", "🎙️"), [
                Item(170, "streaming", "Streaming", "📺"), Item(171, "software", "Software", "💾"), Item(172, "memberships", "Memberships", "🎟️")
            ]),
            (Item(26, "travel", "Travel", "🌴"), [
                Item(180, "accommodation", "Accommodation", "🏨"), Item(181, "travel_insurance", "Travel Insurance", "🛡️"),
                Item(182, "tours", "Tours", "🎒"), Item(183, "travel_documents", "Travel Documents", "🛂")
            ]),
            (Item(27, "entertainment", "Entertainment", "🍹"), [
                Item(190, "nightlife", "Bars & Nightlife", "🍸"), Item(191, "cinema", "Cinema", "🎬"),
                Item(192, "games", "Games", "🎮"), Item(193, "events", "Events", "🎟️")
            ]),
            (Item(4, "health", "Health", "🩺"), [
                Item(200, "gym", "Gym", "🏋️"), Item(201, "nutrition", "Nutrition", "🥗"),
                Item(202, "pharmacy", "Pharmacy", "💊"), Item(203, "doctor_visits", "Doctor Visits", "🏥")
            ]),
            (Item(28, "beauty", "Beauty", "💄"), [
                Item(210, "haircut", "Haircut", "💇"), Item(211, "skincare", "Skincare", "🧴"),
                Item(212, "cosmetics", "Cosmetics", "🪞"), Item(213, "nails", "Nail Care", "💅")
            ]),
            (Item(5, "other", "Other", "🤷"), [])
        ]
        let payments = [cash, Item(10, "card", "Bank card"), Item(11, "transfer", "Transfer")]
        let entries = categories.flatMap { category, children in
            [category.entry(.category)] + children.map { $0.entry(.subcategory, parent: category.id) }
        }
        return Dictionary(uniqueKeysWithValues: entries + payments.map { $0.entry(.payment) }).merging(income) { first, _ in first }
    }()

    static let income = Dictionary(uniqueKeysWithValues: [
        Item(300, "income.salary", "Salary", "💼"), Item(301, "income.freelance", "Freelance", "💻"),
        Item(302, "income.interest", "Interest", "🏦"), Item(303, "income.gift", "Gift", "🎁"),
        Item(304, "income.part_time", "Part-Time Work", "🕒"), Item(305, "income.contract", "Contract", "📄"),
        Item(306, "income.debt_repayment", "Debt Repayment", "↩️")
    ].map { $0.entry(.category, operationType: .income) })

    // An older CloudKit ledger could reference these choices without storing their seed records.
    private static let retired = Dictionary(uniqueKeysWithValues: [
        Item(3, "home", "Home").entry(.category),
        Item(7, "cafes", "Cafés").entry(.subcategory, parent: Item(1, "food", "Food").id),
        Item(8, "delivery", "Delivery").entry(.subcategory, parent: Item(1, "food", "Food").id)
    ])

    static func referenced(_ id: UUID) -> Revision<Choice>? { current[id] ?? retired[id] }
}
