import SwiftUI

private enum CherryTheme {
    static let background = Color(red: 0.055, green: 0.063, blue: 0.082)
    static let panel = Color(red: 0.105, green: 0.118, blue: 0.145)
    static let accent = Color(red: 0.98, green: 0.30, blue: 0.48)
    static let secondary = Color.white.opacity(0.58)
}

private enum CherryAPI {
    static let baseURL = URL(string: "https://cherrygram-api-goqa.onrender.com")!

    struct User: Decodable {
        let id: String
        let username: String
        let displayName: String
        var avatarUrl: String? = nil
    }

    struct AuthResponse: Decodable {
        let user: User
        let token: String
    }

    struct Member: Decodable, Identifiable, Hashable {
        let id: String
        let username: String
        let displayName: String
    }

    struct Conversation: Decodable, Identifiable, Hashable {
        let id: String
        let title: String?
        let members: [Member]
    }

    struct Message: Decodable, Identifiable {
        let id: String
        let body: String
        let createdAt: String?
        let senderId: String
        let username: String?
        let displayName: String?
    }

    struct ConversationsResponse: Decodable { let conversations: [Conversation] }
    struct MessagesResponse: Decodable { let messages: [Message] }
    struct MessageResponse: Decodable { let message: Message }
    struct ErrorResponse: Decodable { let error: String }

    enum APIError: LocalizedError {
        case invalidResponse
        case server(String)
        case connection(String)

        var errorDescription: String? {
            switch self {
            case .invalidResponse: return "Сервер вернул непонятный ответ."
            case .server(let message): return message
            case .connection(let message): return message
            }
        }
    }

    private static func request<T: Decodable>(_ path: String, method: String = "GET", token: String? = nil, body: [String: Any]? = nil) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            guard (200..<300).contains(http.statusCode) else {
                let message = (try? decoder.decode(ErrorResponse.self, from: data).error) ?? "Ошибка сервера (\(http.statusCode))."
                throw APIError.server(message)
            }
            return try decoder.decode(T.self, from: data)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.connection("Не удалось подключиться. Проверь интернет и доступность сервера.")
        }
    }

    static func login(username: String, password: String) async throws -> AuthResponse {
        try await request("api/auth/login", method: "POST", body: ["username": username, "password": password])
    }

    static func register(username: String, password: String, displayName: String) async throws -> AuthResponse {
        try await request("api/auth/register", method: "POST", body: ["username": username, "password": password, "displayName": displayName])
    }

    static func conversations(token: String) async throws -> [Conversation] {
        (try await request("api/conversations", token: token) as ConversationsResponse).conversations
    }

    static func messages(token: String, conversationId: String) async throws -> [Message] {
        (try await request("api/conversations/\(conversationId)/messages", token: token) as MessagesResponse).messages
    }

    static func send(token: String, conversationId: String, body: String) async throws -> Message {
        (try await request("api/conversations/\(conversationId)/messages", method: "POST", token: token, body: ["body": body]) as MessageResponse).message
    }
}

struct ContentView: View {
    @AppStorage("cherrygram.sessionToken") private var sessionToken = ""
    @State private var currentUser: CherryAPI.User?
    @State private var conversations: [CherryAPI.Conversation] = []
    @State private var selectedTab = 0
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if sessionToken.isEmpty {
                AuthView { user, token in
                    currentUser = user
                    sessionToken = token
                    Task { await loadConversations() }
                }
            } else {
                mainView
                    .task { await loadConversations() }
            }
        }
        .preferredColorScheme(.dark)
        .tint(CherryTheme.accent)
    }

    private var mainView: some View {
        NavigationStack {
            ZStack {
                CherryTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    if selectedTab == 0 { chatList }
                    else { placeholder }
                    tabBar
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CherryAPI.Conversation.self) { conversation in
                ConversationView(token: sessionToken, conversation: conversation)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("CHERRYGRAM")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(CherryTheme.accent)
                    Text(["Чаты", "Контакты", "Звонки", "Настройки"][selectedTab])
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Button { Task { await loadConversations() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .accessibilityLabel("Обновить чаты")
            }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(CherryTheme.secondary)
                TextField("Поиск по чатам", text: $searchText)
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
            if isLoading && conversations.isEmpty {
                ProgressView().tint(CherryTheme.accent).padding(.top, 60)
            } else if let errorMessage, conversations.isEmpty {
                emptyState(symbol: "wifi.exclamationmark", title: "Нет подключения", message: errorMessage)
            } else if conversations.isEmpty {
                emptyState(symbol: "bubble.left.and.bubble.right", title: "Пока нет чатов", message: "Найди пользователя и начни своё первое общение в Cherrygram.")
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(filteredConversations) { conversation in
                        NavigationLink(value: conversation) {
                            conversationRow(conversation)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .refreshable { await loadConversations() }
    }

    private var filteredConversations: [CherryAPI.Conversation] {
        conversations.filter { conversation in
            let name = conversation.title ?? conversation.members.map(\.displayName).joined(separator: ", ")
            return searchText.isEmpty || name.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func conversationRow(_ conversation: CherryAPI.Conversation) -> some View {
        let otherMembers = conversation.members.filter { $0.id != currentUser?.id }
        let title = conversation.title ?? otherMembers.first?.displayName ?? otherMembers.first?.username ?? "Новый чат"
        return HStack(spacing: 13) {
            ZStack {
                Circle().fill(CherryTheme.accent.opacity(0.16))
                Image(systemName: conversation.members.count > 2 ? "person.2.fill" : "person.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(CherryTheme.accent)
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                Text(otherMembers.map { "@\($0.username)" }.joined(separator: ", "))
                    .font(.system(size: 13)).foregroundStyle(CherryTheme.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(CherryTheme.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private func emptyState(symbol: String, title: String, message: String) -> some View {
        VStack(spacing: 13) {
            Image(systemName: symbol).font(.system(size: 38, weight: .light)).foregroundStyle(CherryTheme.accent)
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
            Text(message).font(.system(size: 14)).foregroundStyle(CherryTheme.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 35)
        }
        .frame(maxWidth: .infinity).padding(.top, 70)
    }

    private var placeholder: some View {
        VStack(spacing: 14) {
            Image(systemName: ["", "person.2", "phone", "gearshape"][selectedTab])
                .font(.system(size: 42, weight: .light)).foregroundStyle(CherryTheme.accent)
            Text(["", "Контакты", "Звонки", "Настройки"][selectedTab])
                .font(.system(size: 23, weight: .bold)).foregroundStyle(.white)
            Text("Этот раздел подключим следующим этапом.")
                .font(.system(size: 14)).foregroundStyle(CherryTheme.secondary)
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
        .padding(.top, 12).padding(.bottom, 8)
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
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func loadConversations() async {
        guard !sessionToken.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            conversations = try await CherryAPI.conversations(token: sessionToken)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            if (error as? CherryAPI.APIError)?.localizedDescription == "Invalid or expired token" {
                sessionToken = ""
            }
        }
    }
}

private struct AuthView: View {
    let onAuthenticated: (CherryAPI.User, String) -> Void
    @State private var isRegistering = false
    @State private var username = ""
    @State private var displayName = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            CherryTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 28).fill(CherryTheme.accent.opacity(0.15))
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 38, weight: .semibold)).foregroundStyle(CherryTheme.accent)
                }
                .frame(width: 88, height: 88)
                Text("CHERRYGRAM")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(3).foregroundStyle(CherryTheme.accent).padding(.top, 24)
                Text(isRegistering ? "Создать аккаунт" : "С возвращением")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundStyle(.white).padding(.top, 9)
                Text("Твой собственный мир общения.")
                    .font(.system(size: 14)).foregroundStyle(CherryTheme.secondary).padding(.top, 7)
                VStack(spacing: 12) {
                    if isRegistering {
                        authField("Как тебя зовут", text: $displayName, symbol: "person")
                    }
                    authField("Имя пользователя", text: $username, symbol: "at")
                        .textInputAutocapitalization(.never)
                    SecureField("Пароль (минимум 10 символов)", text: $password)
                        .textContentType(isRegistering ? .newPassword : .password)
                        .padding(.horizontal, 15).frame(height: 54)
                        .background(CherryTheme.panel, in: RoundedRectangle(cornerRadius: 15))
                        .foregroundStyle(.white)
                }
                .padding(.top, 30)
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 13)).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
                }
                Button { Task { await submit() } } label: {
                    HStack {
                        if isLoading { ProgressView().tint(.white) }
                        Text(isRegistering ? "Создать аккаунт" : "Войти")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 56)
                    .background(CherryTheme.accent, in: RoundedRectangle(cornerRadius: 16))
                }
                .disabled(isLoading || username.isEmpty || password.isEmpty || (isRegistering && displayName.isEmpty))
                .opacity(isLoading ? 0.7 : 1)
                .padding(.top, 18)
                Button(isRegistering ? "Уже есть аккаунт? Войти" : "Нет аккаунта? Создать")
                    { withAnimation(.easeInOut(duration: 0.2)) { isRegistering.toggle(); errorMessage = nil } }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                    .padding(.top, 22)
                Spacer()
                Text("Независимый мессенджер Cherrygram")
                    .font(.system(size: 11)).foregroundStyle(CherryTheme.secondary).padding(.bottom, 22)
            }
            .padding(.horizontal, 26)
        }
    }

    private func authField(_ placeholder: String, text: Binding<String>, symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).foregroundStyle(CherryTheme.secondary)
            TextField(placeholder, text: text).foregroundStyle(.white).autocorrectionDisabled()
        }
        .padding(.horizontal, 15).frame(height: 54)
        .background(CherryTheme.panel, in: RoundedRectangle(cornerRadius: 15))
    }

    @MainActor
    private func submit() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result: CherryAPI.AuthResponse
            if isRegistering {
                result = try await CherryAPI.register(username: username.trimmingCharacters(in: .whitespacesAndNewlines), password: password, displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines))
            } else {
                result = try await CherryAPI.login(username: username.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            }
            onAuthenticated(result.user, result.token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ConversationView: View {
    let token: String
    let conversation: CherryAPI.Conversation
    @Environment(\.dismiss) private var dismiss
    @State private var messages: [CherryAPI.Message] = []
    @State private var draft = ""
    @State private var isSending = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            CherryTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages) { message in
                            HStack {
                                if message.senderId == messages.first?.senderId { Spacer(minLength: 45) }
                                Text(message.body)
                                    .font(.system(size: 15)).foregroundStyle(.white)
                                    .padding(.horizontal, 14).padding(.vertical, 11)
                                    .background(CherryTheme.panel, in: RoundedRectangle(cornerRadius: 17))
                                if message.senderId != messages.first?.senderId { Spacer(minLength: 45) }
                            }
                        }
                    }
                    .padding(16)
                }
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 12)).foregroundStyle(.red).padding(.horizontal)
                }
                HStack(spacing: 10) {
                    TextField("Сообщение", text: $draft, axis: .vertical)
                        .lineLimit(1...4).padding(12)
                        .background(CherryTheme.panel, in: RoundedRectangle(cornerRadius: 18))
                        .foregroundStyle(.white)
                    Button { Task { await sendMessage() } } label: {
                        Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white).frame(width: 44, height: 44)
                            .background(CherryTheme.accent, in: Circle())
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                }
                .padding(12)
            }
        }
        .navigationTitle(conversation.title ?? conversation.members.first?.displayName ?? "Чат")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await loadMessages() }
    }

    @MainActor
    private func loadMessages() async {
        do { messages = try await CherryAPI.messages(token: token, conversationId: conversation.id) }
        catch { errorMessage = error.localizedDescription }
    }

    @MainActor
    private func sendMessage() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSending = true
        defer { isSending = false }
        do {
            let message = try await CherryAPI.send(token: token, conversationId: conversation.id, body: text)
            messages.append(message)
            draft = ""
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }
}
