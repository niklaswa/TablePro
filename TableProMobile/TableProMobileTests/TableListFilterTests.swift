import Foundation
import Testing
import TableProModels
@testable import TableProMobile

@Suite("TableListFilter")
struct TableListFilterTests {
    private let tables = [
        TableInfo(name: "orders", type: .table),
        TableInfo(name: "order_items", type: .table),
        TableInfo(name: "customers", type: .table),
        TableInfo(name: "recent_orders", type: .view)
    ]

    @Test("an empty query keeps every table")
    func emptyQueryKeepsAll() {
        #expect(TableListFilter.matching(tables, query: "").count == 4)
    }

    @Test("a query matches anywhere in the name, ignoring case")
    func queryMatchesCaseInsensitively() {
        let matches = TableListFilter.matching(tables, query: "ORDER").map(\.name)
        #expect(matches == ["orders", "order_items", "recent_orders"])
    }

    @Test("a query that matches nothing returns nothing")
    func queryWithoutMatches() {
        #expect(TableListFilter.matching(tables, query: "zzz").isEmpty)
    }

    @Test("views are listed in their own section")
    func viewsAreSeparated() {
        let sections = TableListFilter.sections(for: tables)
        #expect(sections.count == 2)
        #expect(sections[0].items.map(\.name) == ["orders", "order_items", "customers"])
        #expect(sections[1].items.map(\.name) == ["recent_orders"])
    }

    @Test("a section with no members is left out")
    func emptySectionIsOmitted() {
        let sections = TableListFilter.sections(for: [TableInfo(name: "recent_orders", type: .view)])
        #expect(sections.count == 1)
        #expect(sections[0].items.map(\.name) == ["recent_orders"])
    }
}
