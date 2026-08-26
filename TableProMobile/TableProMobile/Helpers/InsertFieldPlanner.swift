import Foundation
import TableProDatabase
import TableProModels

nonisolated enum InsertFieldMode: Sendable, Equatable {
    case databaseDefault
    case null
    case literal
}

nonisolated enum InsertFieldPlanner {
    static func isAutoIncrement(_ column: ColumnInfo) -> Bool {
        column.isPrimaryKey && column.typeName.uppercased().contains("INT")
    }

    static func supportsDatabaseDefault(_ column: ColumnInfo) -> Bool {
        column.defaultValue != nil || isAutoIncrement(column)
    }

    static func initialMode(for column: ColumnInfo) -> InsertFieldMode {
        if supportsDatabaseDefault(column) { return .databaseDefault }
        if column.isNullable { return .null }
        return .literal
    }

    static func initialModes(for columns: [ColumnInfo]) -> [InsertFieldMode] {
        columns.map(initialMode)
    }

    static func statement(
        table: String,
        schema: String?,
        type: DatabaseType,
        driver: any DatabaseDriver,
        columns: [ColumnInfo],
        modes: [InsertFieldMode],
        texts: [String]
    ) -> String {
        var insertColumns: [String] = []
        var insertValues: [String?] = []

        for (index, column) in columns.enumerated() {
            let mode = index < modes.count ? modes[index] : .databaseDefault
            let text = index < texts.count ? texts[index] : ""

            switch mode {
            case .databaseDefault:
                continue
            case .null:
                insertColumns.append(column.name)
                insertValues.append(nil)
            case .literal:
                if column.isPrimaryKey, text.isEmpty { continue }
                insertColumns.append(column.name)
                insertValues.append(text)
            }
        }

        return SQLBuilder.buildInsert(
            table: table,
            schema: schema,
            type: type,
            driver: driver,
            columns: insertColumns,
            values: insertValues
        )
    }
}
