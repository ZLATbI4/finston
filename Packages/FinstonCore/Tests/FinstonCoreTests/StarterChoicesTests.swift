import FinstonCore
import Foundation
import XCTest

final class StarterChoicesTests: XCTestCase {
    func testNewLedgerIncludesTheLocalizedStarterTree() throws {
        let expected: [String: Set<String>] = [
            "food": ["groceries", "fast_food", "restaurants", "coffee"],
            "transport": ["taxi", "train", "flights", "subway", "bus"],
            "clothing": ["shoes", "underwear", "other"],
            "housing": ["utilities", "rent"],
            "mobile_internet": ["mobile_plan", "internet", "other"],
            "electronics": ["devices", "accessories", "repairs"],
            "housekeeping": ["cleaning_supplies", "household_supplies", "cleaning_services"],
            "subscriptions": ["streaming", "software", "memberships"],
            "travel": ["accommodation", "travel_insurance", "tours", "travel_documents"],
            "entertainment": ["nightlife", "cinema", "games", "events"],
            "health": ["gym", "nutrition", "pharmacy", "doctor_visits"],
            "beauty": ["haircut", "skincare", "cosmetics", "nails"],
            "other": []
        ]
        let ledger = Ledger()
        let categories = ledger.options(.category)
        XCTAssertTrue(ledger.entries.isEmpty)
        XCTAssertEqual(categories.count, 13)
        XCTAssertEqual(ledger.options(.payment).count, 3)
        let income = ledger.options(.category, operationType: .income)
        XCTAssertEqual(Set(income.map(\.name)), ["Salary", "Freelance", "Interest", "Gift", "Part-Time Work", "Contract", "Debt Repayment"])
        XCTAssertTrue(income.allSatisfy { $0.emoji != nil && ledger.options(.subcategory, parent: $0.id).isEmpty })
        XCTAssertEqual(ledger.choices.count, 65)
        for category in categories {
            let key = try XCTUnwrap(category.localizationKey)
            let keys = try XCTUnwrap(expected[String(key.dropFirst("choice.".count))])
            let children = ledger.options(.subcategory, parent: category.id)
            XCTAssertEqual(Set(children.compactMap(\.localizationKey)), Set(keys.map { "choice.\($0)" }))
            for choice in [category] + children {
                let emoji = try XCTUnwrap(choice.emoji)
                XCTAssertEqual(emoji.count, 1)
                XCTAssertTrue(try Choice.isEmoji(XCTUnwrap(emoji.first)))
            }
        }
        XCTAssertEqual(Ledger().choices, ledger.choices)
    }

    func testStarterChangesAndDeletionSurviveReloadAndSync() throws {
        var ledger = Ledger()
        var housing = try XCTUnwrap(ledger.options(.category).first { $0.name == "Housing" })
        let clothing = try XCTUnwrap(ledger.options(.category).first { $0.name == "Clothing" })
        let children = ledger.options(.subcategory, parent: clothing.id)
        housing.name = "My place"
        housing.localizationKey = nil
        ledger.put(housing)
        let child = Choice(kind: .subcategory, parent: housing.id, name: "Maintenance", emoji: "🔧")
        ledger.put(child)
        ledger.remove(clothing)
        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        var second = Ledger()
        second.merge(cloudItems: restored.cloudItems)
        for candidate in [restored, second] {
            XCTAssertEqual(candidate.choices[housing.id]?.value, housing)
            XCTAssertEqual(candidate.choices[child.id]?.value, child)
            XCTAssertFalse(candidate.options(.category).contains { $0.id == clothing.id })
            XCTAssertTrue(children.allSatisfy { candidate.choices[$0.id] != nil && candidate.choices[$0.id]?.value == nil })
        }
    }

    func testHealthRetainsItsLegacyIDAndSavedName() throws {
        let health = try XCTUnwrap(Ledger().options(.category).first { $0.localizationKey == "choice.health" })
        XCTAssertEqual(health.id.uuidString, "00000000-0000-4000-8000-000000000004")
        var edited = health
        edited.name = "My healthcare"
        edited.localizationKey = nil
        edited.emoji = nil
        let expense = Expense(amount: 30, currency: "USD", category: health.id)
        var existing = Ledger()
        existing.choices = [edited.id: Revision(edited)]
        existing.put(expense)
        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(existing))
        XCTAssertEqual(restored.options(.category), [edited])
        XCTAssertEqual(restored.entries.first?.category, edited.id)
    }

    func testCloudMergeRestoresReferencedSeedsWithoutChangingExistingCatalog() throws {
        let foodID = try XCTUnwrap(UUID(uuidString: "00000000-0000-4000-8000-000000000001"))
        let homeID = try XCTUnwrap(UUID(uuidString: "00000000-0000-4000-8000-000000000003"))
        let legacyFood = Choice(id: foodID, kind: .category, name: "Food", localizationKey: "choice.food")
        var existing = Ledger()
        existing.choices = [foodID: Revision(legacyFood, timestamp: .distantPast, token: "")]
        existing = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(existing))
        existing.merge(cloudItems: [])
        XCTAssertEqual(existing.options(.category), [legacyFood])

        let newTravel = try XCTUnwrap(Ledger().options(.category).first { $0.name == "Travel" })
        let homeExpense = Expense(amount: 12, currency: "USD", category: homeID)
        let travelExpense = Expense(amount: 20, currency: "USD", category: newTravel.id)
        existing.merge(cloudItems: [.expense(homeExpense.id, Revision(homeExpense)), .expense(travelExpense.id, Revision(travelExpense))])
        XCTAssertEqual(existing.choices[homeID]?.value?.localizationKey, "choice.home")
        XCTAssertEqual(existing.choices[newTravel.id]?.value, newTravel)
        XCTAssertEqual(existing.options(.category).count, 3)
        XCTAssertEqual(Set(existing.entries.map(\.id)), [homeExpense.id, travelExpense.id])
    }
}
