import SwiftUI
import TableProDatabase
import TableProModels

struct TableListView: View {
    @Environment(ConnectionCoordinator.self) private var coordinator

    var searchText: String = ""

    private var connection: DatabaseConnection { coordinator.connection }
    private var tables: [TableInfo] { coordinator.tables }
    private var session: ConnectionSession? { coordinator.session }

    @State private var tableToTruncate: TableInfo?
    @State private var tableToDrop: TableInfo?
    @State private var errorMessage = ""
    @State private var showError = false

    private var showTruncateConfirmation: Binding<Bool> {
        Binding(
            get: { tableToTruncate != nil },
            set: { if !$0 { tableToTruncate = nil } }
        )
    }

    private var showDropConfirmation: Binding<Bool> {
        Binding(
            get: { tableToDrop != nil },
            set: { if !$0 { tableToDrop = nil } }
        )
    }

    private var filteredTables: [TableInfo] {
        TableListFilter.matching(tables, query: searchText)
    }

    private var tableSections: [(title: String, items: [TableInfo])] {
        TableListFilter.sections(for: filteredTables)
    }

    var body: some View {
        List {
            ForEach(tableSections, id: \.title) { sectionTitle, items in
                Section {
                    ForEach(items) { table in
                        NavigationLink(value: table) {
                            TableRow(table: table)
                        }
                        .contextMenu {
                            Button {
                                ClipboardExporter.copyToClipboard(table.name)
                            } label: {
                                Label("Copy Name", systemImage: "doc.on.doc")
                            }

                            let isView = table.type == .view || table.type == .materializedView
                            if !isView && !connection.safeModeLevel.blocksWrites {
                                Divider()

                                Button(role: .destructive) {
                                    tableToTruncate = table
                                } label: {
                                    Label("Truncate Table", systemImage: "trash.slash")
                                }

                                Button(role: .destructive) {
                                    tableToDrop = table
                                } label: {
                                    Label("Drop Table", systemImage: "trash")
                                }
                            }
                        }
                        .hoverEffect()
                    }
                } header: {
                    HStack {
                        Text(verbatim: sectionTitle)
                        Spacer()
                        Text("\(items.count)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await coordinator.refreshTables()
        }
        .onAppear {
            coordinator.navigateToPendingTable()
        }
        .overlay {
            if tables.isEmpty {
                ContentUnavailableView(
                    "No Tables",
                    systemImage: "tablecells",
                    description: Text("This database has no tables.")
                )
            } else if filteredTables.isEmpty && !searchText.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .confirmationDialog(
            String(localized: "Truncate Table"),
            isPresented: showTruncateConfirmation,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Truncate"), role: .destructive) {
                if let table = tableToTruncate {
                    Task {
                        do {
                            let quoted = SQLBuilder.quoteIdentifier(table.name, for: connection.type)
                            _ = try await session?.driver.execute(query: "TRUNCATE TABLE \(quoted)")
                            await coordinator.refreshTables()
                        } catch {
                            errorMessage = error.localizedDescription
                            showError = true
                        }
                    }
                }
            }
        } message: {
            if let table = tableToTruncate {
                Text("All data in \"\(table.name)\" will be permanently deleted.")
            }
        }
        .confirmationDialog(
            String(localized: "Drop Table"),
            isPresented: showDropConfirmation,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Drop"), role: .destructive) {
                if let table = tableToDrop {
                    Task {
                        do {
                            let quoted = SQLBuilder.quoteIdentifier(table.name, for: connection.type)
                            _ = try await session?.driver.execute(query: "DROP TABLE \(quoted)")
                            await coordinator.refreshTables()
                        } catch {
                            errorMessage = error.localizedDescription
                            showError = true
                        }
                    }
                }
            }
        } message: {
            if let table = tableToDrop {
                Text("The table \"\(table.name)\" and all its data will be permanently deleted.")
            }
        }
        .alert("Error", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

}

private struct TableRow: View {
    let table: TableInfo

    private var isView: Bool { table.type == .view || table.type == .materializedView }

    var body: some View {
        RowItemLabel(title: table.name) {
            Image(systemName: isView ? "eye" : "tablecells")
                .foregroundStyle(.secondary)
                .frame(width: 24)
        } trailing: {
            if let rowCount = table.rowCount {
                MetadataBadge(formatRowCount(rowCount))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(Text("Opens table data"))
    }

    private var accessibilityLabel: Text {
        let kind = isView ? String(localized: "View") : String(localized: "Table")
        if let rowCount = table.rowCount {
            return Text("\(kind), \(table.name), \(rowCount) rows")
        }
        return Text("\(kind), \(table.name)")
    }

    private func formatRowCount(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1000 {
            return String(format: "%.1fK", Double(count) / 1000)
        }
        return "\(count)"
    }
}
