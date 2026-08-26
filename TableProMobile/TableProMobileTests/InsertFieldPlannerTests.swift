import Foundation
import Testing
import TableProModels
@testable import TableProMobile

@Suite("InsertFieldPlanner")
struct InsertFieldPlannerTests {
    private let columns = [
        ColumnInfo(name: "id", typeName: "int(11)", isPrimaryKey: true, isNullable: false, ordinalPosition: 0),
        ColumnInfo(
            name: "created_at",
            typeName: "datetime",
            isNullable: false,
            defaultValue: "current_timestamp()",
            ordinalPosition: 1
        ),
        ColumnInfo(name: "code", typeName: "varchar(32)", isNullable: false, ordinalPosition: 2),
        ColumnInfo(name: "bound_user", typeName: "int(11)", isNullable: true, ordinalPosition: 3)
    ]

    private func driver() -> MockDatabaseDriver { MockDatabaseDriver() }

    @Test("a column with a default starts on the database default")
    func defaultColumnStartsOnDefault() {
        let modes = InsertFieldPlanner.initialModes(for: columns)
        #expect(modes[1] == .databaseDefault)
    }

    @Test("an auto-increment primary key starts on the database default")
    func autoIncrementStartsOnDefault() {
        let modes = InsertFieldPlanner.initialModes(for: columns)
        #expect(modes[0] == .databaseDefault)
    }

    @Test("a nullable column without a default starts on NULL")
    func nullableStartsOnNull() {
        let modes = InsertFieldPlanner.initialModes(for: columns)
        #expect(modes[3] == .null)
    }

    @Test("a NOT NULL column without a default starts on a typed value")
    func requiredStartsOnLiteral() {
        let modes = InsertFieldPlanner.initialModes(for: columns)
        #expect(modes[2] == .literal)
    }

    @Test("a column left on its default is left out of the statement")
    func defaultColumnIsOmitted() {
        let sql = InsertFieldPlanner.statement(
            table: "vouchers",
            schema: nil,
            type: .mysql,
            driver: driver(),
            columns: columns,
            modes: [.databaseDefault, .databaseDefault, .literal, .null],
            texts: ["", "", "ABC", ""]
        )
        #expect(sql == "INSERT INTO `vouchers` (`code`, `bound_user`) VALUES ('ABC', NULL)")
    }

    @Test("an empty value on a NOT NULL column without a default is sent as an empty string")
    func emptyLiteralIsSent() {
        let sql = InsertFieldPlanner.statement(
            table: "vouchers",
            schema: nil,
            type: .mysql,
            driver: driver(),
            columns: columns,
            modes: [.databaseDefault, .databaseDefault, .literal, .databaseDefault],
            texts: ["", "", "", ""]
        )
        #expect(sql == "INSERT INTO `vouchers` (`code`) VALUES ('')")
    }

    @Test("an empty primary key is left out of the statement")
    func emptyPrimaryKeyIsOmitted() {
        let sql = InsertFieldPlanner.statement(
            table: "vouchers",
            schema: nil,
            type: .mysql,
            driver: driver(),
            columns: columns,
            modes: [.literal, .databaseDefault, .literal, .databaseDefault],
            texts: ["", "", "ABC", ""]
        )
        #expect(sql == "INSERT INTO `vouchers` (`code`) VALUES ('ABC')")
    }

    @Test("a row of nothing but defaults inserts a default row")
    func allDefaultsInsertsDefaultRow() {
        let mysql = InsertFieldPlanner.statement(
            table: "vouchers",
            schema: nil,
            type: .mysql,
            driver: driver(),
            columns: columns,
            modes: [.databaseDefault, .databaseDefault, .databaseDefault, .databaseDefault],
            texts: ["", "", "", ""]
        )
        #expect(mysql == "INSERT INTO `vouchers` () VALUES ()")

        let postgres = InsertFieldPlanner.statement(
            table: "vouchers",
            schema: "public",
            type: .postgresql,
            driver: driver(),
            columns: columns,
            modes: [.databaseDefault, .databaseDefault, .databaseDefault, .databaseDefault],
            texts: ["", "", "", ""]
        )
        #expect(postgres == #"INSERT INTO "public"."vouchers" DEFAULT VALUES"#)
    }
}
