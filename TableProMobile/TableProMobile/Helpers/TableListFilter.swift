import Foundation
import TableProModels

nonisolated enum TableListFilter {
    static func matching(_ tables: [TableInfo], query: String) -> [TableInfo] {
        guard !query.isEmpty else { return tables }
        return tables.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    static func sections(for tables: [TableInfo]) -> [(title: String, items: [TableInfo])] {
        let tableItems = tables.filter { $0.type == .table || $0.type == .systemTable }
        let viewItems = tables.filter { $0.type == .view || $0.type == .materializedView }

        var sections: [(title: String, items: [TableInfo])] = []
        if !tableItems.isEmpty {
            sections.append((String(localized: "Tables"), tableItems))
        }
        if !viewItems.isEmpty {
            sections.append((String(localized: "Views"), viewItems))
        }
        return sections
    }
}
