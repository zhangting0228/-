import SwiftUI

struct RootView: View {
    @State private var selectedTab: AppTab = .organize
    @State private var ambientTone = AmbientTone.cocoa

    var body: some View {
        ZStack {
            AlbumBackdrop(tone: ambientTone)

            Group {
                switch selectedTab {
                case .organize:
                    OrganizerView(scope: .all, ambientTone: $ambientTone)
                case .videos:
                    OrganizerView(scope: .videos, ambientTone: $ambientTone)
                case .pending:
                    PendingDeletionView()
                case .profile:
                    ProfileView()
                }
            }
            .safeAreaPadding(.bottom, 88)

            VStack {
                Spacer()
                BottomBar(selectedTab: $selectedTab)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 8)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct BottomBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 20, weight: .semibold))
                            .symbolEffect(.bounce, value: selectedTab == tab)
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(selectedTab == tab ? Palette.orange : Palette.oat)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background {
                        if selectedTab == tab {
                            Capsule()
                                .fill(Palette.deepCocoa.opacity(0.82))
                                .overlay {
                                    Capsule()
                                        .stroke(Palette.terracotta.opacity(0.3), lineWidth: 1)
                                }
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule()
                .stroke(Palette.oat.opacity(0.14), lineWidth: 1)
        }
    }
}
