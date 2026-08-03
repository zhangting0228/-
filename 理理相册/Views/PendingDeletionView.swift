import Photos
import SwiftUI

struct PendingDeletionView: View {
    @EnvironmentObject private var library: PhotoLibraryStore
    @State private var selectedIDs: Set<String> = []
    @State private var isDeleting = false
    @State private var showDeleteConfirmation = false
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 16) {
            header
            summary

            if library.pendingAssets.isEmpty {
                emptyState
            } else {
                selectionBar
                assetGrid
            }

            if !library.pendingAssets.isEmpty {
                actionBar
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .onAppear(perform: selectAll)
        .onChange(of: library.pendingDeletionIDs) { _, ids in
            selectedIDs.formIntersection(ids)
        }
        .confirmationDialog(
            "删除 \(selectedIDs.count) 个项目？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("从系统相册删除", role: .destructive) {
                deleteSelected()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("iOS 会再次请求确认。删除后的项目可在系统“最近删除”相簿中恢复。")
        }
        .alert("删除未完成", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("待删除")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat)
                Text("删除前再看一遍")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.oat.opacity(0.58))
            }
            Spacer()
            Text("\(library.pendingAssets.count) 项")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.orange)
        }
    }

    private var summary: some View {
        OrganicCard {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Palette.terracotta.opacity(0.22))
                        .frame(width: 56, height: 56)
                    Image(systemName: "trash.fill")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(Palette.orange)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("安全复核区")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.oat)
                    Text("这里的项目尚未从系统相册删除")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.oat.opacity(0.6))
                }
                Spacer()
            }
            .padding(18)
        }
    }

    private var selectionBar: some View {
        HStack {
            Text("已选择 \(selectedIDs.count) 项")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.oat)
            Spacer()
            Button(selectedIDs.count == library.pendingAssets.count ? "取消全选" : "全选") {
                if selectedIDs.count == library.pendingAssets.count {
                    selectedIDs.removeAll()
                } else {
                    selectAll()
                }
            }
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.orange)
        }
    }

    private var assetGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(library.pendingAssets, id: \.localIdentifier) { asset in
                    Button {
                        toggle(asset)
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            AssetImageView(asset: asset, contentMode: .fill)
                                .frame(height: 132)
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(
                                            selectedIDs.contains(asset.localIdentifier)
                                                ? Palette.orange
                                                : Palette.oat.opacity(0.12),
                                            lineWidth: selectedIDs.contains(asset.localIdentifier) ? 3 : 1
                                        )
                                }

                            Image(systemName: selectedIDs.contains(asset.localIdentifier)
                                  ? "checkmark.circle.fill"
                                  : "circle")
                                .font(.system(size: 21, weight: .bold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(
                                    selectedIDs.contains(asset.localIdentifier) ? Palette.deepCocoa : Palette.oat,
                                    selectedIDs.contains(asset.localIdentifier) ? Palette.orange : Palette.deepCocoa.opacity(0.5)
                                )
                                .padding(8)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(selectedIDs.contains(asset.localIdentifier) ? "取消选择" : "选择")
                }
            }
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button {
                for id in selectedIDs {
                    library.removeFromPending(localIdentifier: id)
                }
                selectedIDs.removeAll()
            } label: {
                Label("移出待删除", systemImage: "arrow.uturn.backward")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryAlbumButtonStyle())
            .disabled(selectedIDs.isEmpty)

            Button {
                showDeleteConfirmation = true
            } label: {
                if isDeleting {
                    ProgressView()
                        .tint(Palette.deepCocoa)
                        .frame(maxWidth: .infinity)
                } else {
                    Label("确认删除", systemImage: "trash.fill")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(PrimaryAlbumButtonStyle())
            .disabled(selectedIDs.isEmpty || isDeleting)
        }
    }

    private var emptyState: some View {
        VStack {
            OrganicCard {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 44, weight: .medium))
                        .foregroundStyle(Palette.sage)
                    Text("待删除区是空的")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.oat)
                    Text("在整理页向左滑动，项目会先来到这里。")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.oat.opacity(0.6))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 42)
            }
            Spacer()
        }
    }

    private func selectAll() {
        selectedIDs = Set(library.pendingAssets.map(\.localIdentifier))
    }

    private func toggle(_ asset: PHAsset) {
        if selectedIDs.contains(asset.localIdentifier) {
            selectedIDs.remove(asset.localIdentifier)
        } else {
            selectedIDs.insert(asset.localIdentifier)
        }
    }

    private func deleteSelected() {
        let ids = selectedIDs
        isDeleting = true
        Task {
            do {
                try await library.deleteAssets(localIdentifiers: ids)
                selectedIDs.removeAll()
            } catch {
                errorMessage = error.localizedDescription
            }
            isDeleting = false
        }
    }
}

private struct PrimaryAlbumButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.deepCocoa)
            .padding(.vertical, 15)
            .background(Palette.orange.opacity(configuration.isPressed ? 0.72 : 1), in: RoundedRectangle(cornerRadius: 17))
    }
}

private struct SecondaryAlbumButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.oat)
            .padding(.vertical, 15)
            .background(Palette.cocoa.opacity(configuration.isPressed ? 0.55 : 0.82), in: RoundedRectangle(cornerRadius: 17))
            .overlay {
                RoundedRectangle(cornerRadius: 17)
                    .stroke(Palette.clay.opacity(0.42), lineWidth: 1)
            }
    }
}
