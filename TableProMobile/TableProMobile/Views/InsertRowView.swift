import os
import SwiftUI
import TableProDatabase
import TableProModels

struct InsertRowView: View {
    let table: TableInfo
    let columnDetails: [ColumnInfo]
    let session: ConnectionSession?
    let databaseType: DatabaseType
    let safeModeLevel: SafeModeLevel
    var onInserted: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var values: [String]
    @State private var modes: [InsertFieldMode]

    init(
        table: TableInfo,
        columnDetails: [ColumnInfo],
        session: ConnectionSession?,
        databaseType: DatabaseType,
        safeModeLevel: SafeModeLevel = .off,
        onInserted: (() -> Void)? = nil
    ) {
        self.table = table
        self.columnDetails = columnDetails
        self.session = session
        self.databaseType = databaseType
        self.safeModeLevel = safeModeLevel
        self.onInserted = onInserted
        _values = State(initialValue: Array(repeating: "", count: columnDetails.count))
        _modes = State(initialValue: InsertFieldPlanner.initialModes(for: columnDetails))
    }
    @State private var isSaving = false
    @State private var operationError: AppError?
    @State private var showOperationError = false
    @State private var showInsertConfirmation = false
    @State private var pendingInsertSQL: String?
    @State private var hapticSuccess = false
    @State private var hapticError = false

    var body: some View {
        NavigationStack {
            Form {
                ForEach(Array(columnDetails.enumerated()), id: \.offset) { index, column in
                    Section {
                        HStack {
                            switch mode(at: index) {
                            case .databaseDefault:
                                Text(verbatim: "DEFAULT")
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                                    .italic()
                                    .onTapGesture { select(.literal, at: index) }
                            case .null:
                                Text(verbatim: "NULL")
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                                    .italic()
                                    .onTapGesture { select(.literal, at: index) }
                            case .literal:
                                TextField(text: binding(for: index), prompt: placeholder(for: column)) {
                                    Text(verbatim: column.name)
                                }
                                    .font(.body)
                                    .keyboardType(keyboardType(for: column))
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                            }

                            Spacer()

                            if InsertFieldPlanner.supportsDatabaseDefault(column) {
                                ValueModePill(
                                    title: "DEFAULT",
                                    isSelected: mode(at: index) == .databaseDefault
                                ) {
                                    select(.databaseDefault, at: index)
                                }
                            }

                            if column.isNullable {
                                ValueModePill(
                                    title: "NULL",
                                    isSelected: mode(at: index) == .null
                                ) {
                                    select(.null, at: index)
                                }
                            }
                        }
                    } header: {
                        HStack(spacing: 6) {
                            if column.isPrimaryKey {
                                Image(systemName: "key.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                            Text(column.name)

                            if column.isPrimaryKey {
                                Group {
                                    if InsertFieldPlanner.isAutoIncrement(column) {
                                        Text("auto-increment")
                                    } else {
                                        Text("primary key")
                                    }
                                }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            MetadataBadge(column.typeName)
                        }
                    } footer: {
                        if let defaultValue = column.defaultValue {
                            Text("Default: \(defaultValue)")
                                .font(.caption2)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .formStyle(.grouped)
            .navigationTitle("Insert Row")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelButton { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmButton(title: "Save", isInProgress: isSaving) {
                        Task { await insertRow() }
                    }
                    .disabled(isSaving)
                }
            }
            .sensoryFeedback(.success, trigger: hapticSuccess)
            .sensoryFeedback(.error, trigger: hapticError)
            .alert(operationError?.title ?? "Error", isPresented: $showOperationError) {
                Button("OK", role: .cancel) {}
            } message: {
                if let recovery = operationError?.recovery {
                    Text(verbatim: "\(operationError?.message ?? "") \(recovery)")
                } else {
                    Text(operationError?.message ?? "")
                }
            }
            .alert("Insert Row?", isPresented: $showInsertConfirmation) {
                Button(String(localized: "Insert"), role: .destructive) {
                    Task { await executePendingInsert() }
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: {
                Text(String(format: String(localized: "This will insert a row into %@. Continue?"), table.name))
            }
        }
    }

    private func mode(at index: Int) -> InsertFieldMode {
        modes[safe: index] ?? .literal
    }

    private func select(_ mode: InsertFieldMode, at index: Int) {
        guard index < modes.count else { return }
        modes[index] = modes[index] == mode ? .literal : mode
        if modes[index] != .literal, index < values.count {
            values[index] = ""
        }
    }

    private func binding(for index: Int) -> Binding<String> {
        Binding<String>(
            get: { values[safe: index] ?? "" },
            set: { newValue in
                guard index < values.count else { return }
                values[index] = newValue
            }
        )
    }

    private func placeholder(for column: ColumnInfo) -> Text {
        if column.isPrimaryKey { return Text("Auto") }
        if let defaultValue = column.defaultValue { return Text("Default: \(defaultValue)") }
        return Text(verbatim: column.typeName)
    }

    private func keyboardType(for column: ColumnInfo) -> UIKeyboardType {
        let type = column.typeName.uppercased()
        if type.contains("INT") || type.contains("REAL") || type.contains("FLOAT")
            || type.contains("DOUBLE") || type.contains("NUMERIC") || type.contains("DECIMAL")
        {
            return .decimalPad
        }
        return .default
    }

    private func insertRow() async {
        guard let session else { return }

        let sql = buildInsertSQL(driver: session.driver)

        switch safeModeLevel.writePermission {
        case .blocked:
            return
        case .requiresConfirmation:
            pendingInsertSQL = sql
            showInsertConfirmation = true
        case .proceed:
            await executeInsert(sql: sql, session: session)
        }
    }

    private func executePendingInsert() async {
        guard let session, let sql = pendingInsertSQL else { return }
        pendingInsertSQL = nil
        await executeInsert(sql: sql, session: session)
    }

    private func buildInsertSQL(driver: any DatabaseDriver) -> String {
        InsertFieldPlanner.statement(
            table: table.name,
            schema: nil,
            type: databaseType,
            driver: driver,
            columns: columnDetails,
            modes: modes,
            texts: values
        )
    }

    private func executeInsert(sql: String, session: ConnectionSession) async {
        isSaving = true
        defer { isSaving = false }

        do {
            _ = try await session.driver.execute(query: sql)
            hapticSuccess.toggle()
            onInserted?()
            dismiss()
        } catch {
            let context = ErrorContext(operation: "insertRow", databaseType: databaseType)
            operationError = ErrorClassifier.classify(error, context: context)
            showOperationError = true
            hapticError.toggle()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
