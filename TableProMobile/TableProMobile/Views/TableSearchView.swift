import SwiftUI

struct TableSearchView: View {
    @Environment(ConnectionCoordinator.self) private var coordinator

    @SceneStorage("tableList.searchText") private var searchText = ""

    var body: some View {
        TableListView(searchText: searchText)
            .environment(coordinator)
            .searchable(text: $searchText, prompt: "Search tables")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}
