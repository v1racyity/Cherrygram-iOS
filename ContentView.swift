import SwiftUI

private enum CherryTheme {
    static let background = Color(red: 0.055, green: 0.063, blue: 0.082)
    static let panel = Color(red: 0.105, green: 0.118, blue: 0.145)
    static let accent = Color(red: 0.98, green: 0.30, blue: 0.48)
    static let secondary = Color.white.opacity(0.58)
}

private struct ChatItem: Identifiable {
    let id = UUID()
    let name: String
    let message: String
    let time: String
    let symbol: String
    let unread: Int
    let tint: Color
}

struct ContentView: View {
    @State private var selectedTab = 0
    @State private var searchText = ""

    private let chats = [
        ChatItem(name: "Cherrygram News", message: "Welcome to Cherrygram for iOS ✨", time: "12:45", symbol: "crown.fill", unread: 2, tint: .pink),
        ChatItem(name: "Saved Messages", message: "Your personal cloud storage", time: "Вчера", symbol: "bookmark.fill", unread: 0, tint: .blue),
        ChatItem(name: "Telegram", message: "Service notifications", time: "Пн", symbol: "paperplane.fill", unread: 0, tint: .cyan),
        ChatItem(name: "Design Team", message: "The new interface looks amazing!", time: "Вс", symbol: "person.3.fill", unread: 5, tint: .purple)
    ]

    var body: some View {
        ZStack {
            CherryTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if selectedTab == 0 {
                    chatList
                } else {
                    placeholder
                }
                tabBar
            }
        }
        .tint(CherryTheme.accent)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("CHERRYGRAM")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(CherryTheme.accent)
                    Text(tabTitle)
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Button {} label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .accessibilityLabel("Новое сообщение")
            }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(CherryTheme.secondary)
                TextField("Поиск", text: $searchText)
                    .foregroundStyle(.white)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 15)
            .frame(height: 46)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 15))
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private var chatList: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 2) {
                ForEach(chats.filter {
                    searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) || $0.message.localizedCaseInsensitiveContains(searchText)
                }) { chat in
                    HStack(spacing: 13) {
                        ZStack {
                            Circle().fill(chat.tint.opacity(0.18))
                            Image(systemName: chat.symbol)
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(chat.tint)
                        }
                        .frame(width: 54, height: 54)

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(chat.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                                Spacer()
                                Text(chat.time).font(.system(size: 12)).foregroundStyle(CherryTheme.secondary)
                            }
                            HStack {
                                Text(chat.message)
                                    .font(.system(size: 14))
                                    .foregroundStyle(CherryTheme.secondary)
                                    .lineLimit(1)
                                Spacer()
                                if chat.unread > 0 {
                                    Text("\(chat.unread)")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(minWidth: 21, minHeight: 21)
                                        .background(CherryTheme.accent, in: Capsule())
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                }
            }
        }
    }

    private var placeholder: some View {
        VStack(spacing: 14) {
            Image(systemName: tabSymbol)
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(CherryTheme.accent)
            Text(tabTitle)
                .font(.system(size: 23, weight: .bold))
                .foregroundStyle(.white)
            Text("Этот раздел появится в следующих версиях Cherrygram.")
                .font(.system(size: 14))
                .foregroundStyle(CherryTheme.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 38)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tab("bubble.left.and.bubble.right.fill", "Чаты", 0)
            tab("person.2.fill", "Контакты", 1)
            tab("phone.fill", "Звонки", 2)
            tab("gearshape.fill", "Настройки", 3)
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }

    private func tab(_ symbol: String, _ title: String, _ index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(selectedTab == index ? CherryTheme.accent : CherryTheme.secondary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var tabTitle: String {
        ["Чаты", "Контакты", "Звонки", "Настройки"][selectedTab]
    }

    private var tabSymbol: String {
        ["bubble.left.and.bubble.right", "person.2", "phone", "gearshape"][selectedTab]
    }
}