import SwiftUI

private enum CherryTheme {
    static let background = Color(red: 0.035, green: 0.040, blue: 0.060)
    static let surface = Color(red: 0.085, green: 0.095, blue: 0.125)
    static let elevated = Color(red: 0.12, green: 0.13, blue: 0.17)
    static let pink = Color(red: 1.0, green: 0.28, blue: 0.48)
    static let rose = Color(red: 0.82, green: 0.22, blue: 0.43)
    static let muted = Color.white.opacity(0.52)
    static let line = Color.white.opacity(0.075)
    static let gradient = LinearGradient(colors: [pink, rose], startPoint: .topLeading, endPoint: .bottomTrailing)
}

private enum CherryAPI {
    static let baseURL = URL(string: "https://cherrygram-api-goqa.onrender.com")!

    struct User: Decodable, Identifiable {
        let id: String
        let username: String
        let displayName: String
        var avatarUrl: String? = nil
        var bio: String? = nil
    }
    struct AuthResponse: Decodable { let user: User; let token: String }
    struct UserResponse: Decodable { let user: User }
    struct UsersResponse: Decodable { let users: [User] }
    struct Member: Decodable, Identifiable, Hashable {
        let id: String
        let username: String
        let displayName: String
    }
    struct Conversation: Decodable, Identifiable, Hashable {
        let id: String
        let title: String?
        let members: [Member]?
    }
    struct ConversationsResponse: Decodable { let conversations: [Conversation] }
    struct ConversationResponse: Decodable { let conversation: Conversation }
    struct Message: Decodable, Identifiable {
        let id: String
        let body: String
        let createdAt: String?
        let senderId: String
        let username: String?
        let displayName: String?
    }
    struct MessagesResponse: Decodable { let messages: [Message] }
    struct MessageResponse: Decodable { let message: Message }
    struct ErrorResponse: Decodable { let error: String }

    enum APIError: LocalizedError {
        case server(String, Int)
        case connection
        case invalidResponse
        var status: Int? { if case .server(_, let code) = self { return code }; return nil }
        var errorDescription: String? {
            switch self {
            case .server(let message, _): return message
            case .connection: return "Не удалось связаться с сервером. Проверь интернет и попробуй ещё раз."
            case .invalidResponse: return "Сервер вернул некорректный ответ."
            }
        }
    }

    private static func request<T: Decodable>(_ path: String, method: String = "GET", token: String? = nil, body: [String: Any]? = nil, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.timeoutInterval = 25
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
                throw APIError.server(message, http.statusCode)
            }
            return try decoder.decode(T.self, from: data)
        } catch let error as APIError { throw error }
        catch { throw APIError.connection }
    }

    static func login(username: String, password: String) async throws -> AuthResponse {
        try await request("api/auth/login", method: "POST", body: ["username": username, "password": password])
    }
    static func register(username: String, password: String, displayName: String) async throws -> AuthResponse {
        try await request("api/auth/register", method: "POST", body: ["username": username, "password": password, "displayName": displayName])
    }
    static func me(token: String) async throws -> User {
        (try await request("api/me", token: token) as UserResponse).user
    }
    static func searchUsers(token: String, query: String) async throws -> [User] {
        (try await request("api/users/search", token: token, query: [URLQueryItem(name: "q", value: query)]) as UsersResponse).users
    }
    static func createConversation(token: String, memberId: String) async throws -> Conversation {
        (try await request("api/conversations", method: "POST", token: token, body: ["memberIds": [memberId]]) as ConversationResponse).conversation
    }
    static func conversations(token: String) async throws -> [Conversation] {
        (try await request("api/conversations", token: token) as ConversationsResponse).conversations
    }
    static func messages(token: String, id: String) async throws -> [Message] {
        (try await request("api/conversations/\(id)/messages", token: token) as MessagesResponse).messages
    }
    static func send(token: String, id: String, body: String) async throws -> Message {
        (try await request("api/conversations/\(id)/messages", method: "POST", token: token, body: ["body": body]) as MessageResponse).message
    }
}

struct ContentView: View {
    @AppStorage("cherrygram.sessionToken") private var token = ""
    @State private var user: CherryAPI.User?
    @State private var conversations: [CherryAPI.Conversation] = []
    @State private var selectedTab = 0
    @State private var search = ""
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        Group {
            if token.isEmpty {
                AuthView { authenticatedUser, session in
                    user = authenticatedUser
                    token = session
                }
            } else {
                appShell
                    .task { await refreshAll() }
            }
        }
        .preferredColorScheme(.dark)
        .tint(CherryTheme.pink)
    }

    private var appShell: some View {
        NavigationStack {
            ZStack {
                CherryTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    topHeader
                    Group {
                        switch selectedTab {
                        case 0: chatsScreen
                        case 1: ContactsView(token: token) { conversation in
                            Task { await refreshAll() }
                            selectedTab = 0
                            // Navigation is handled by the shared conversation destination.
                            pendingConversation = conversation
                        }
                        default: settingsScreen
                        }
                    }
                    bottomBar
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CherryAPI.Conversation.self) { conversation in
                if let user {
                    ConversationView(token: token, currentUser: user, conversation: conversation)
                }
            }
            .navigationDestination(item: $pendingConversation) { conversation in
                if let user {
                    ConversationView(token: token, currentUser: user, conversation: conversation)
                }
            }
        }
        .task {
            if user == nil { user = try? await CherryAPI.me(token: token) }
        }
    }

    @State private var pendingConversation: CherryAPI.Conversation?

    private var topHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Circle().fill(CherryTheme.pink).frame(width: 7, height: 7)
                    Text("CHERRYGRAM").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(2.5).foregroundStyle(CherryTheme.pink)
                }
                Text(selectedTab == 0 ? "Сообщения" : selectedTab == 1 ? "Люди" : "Профиль")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
            Spacer()
            Button { Task { await refreshAll() } } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 43, height: 43)
                    .background(CherryTheme.surface, in: Circle())
                    .overlay(Circle().stroke(CherryTheme.line, lineWidth: 1))
            }
        }
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 18)
    }

    private var chatsScreen: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(CherryTheme.muted)
                TextField("Поиск по чатам", text: $search)
                    .foregroundStyle(.white).autocorrectionDisabled()
            }
            .padding(.horizontal, 15).frame(height: 48)
            .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(CherryTheme.line, lineWidth: 1))
            .padding(.horizontal, 20)

            ScrollView(showsIndicators: false) {
                if loading && conversations.isEmpty {
                    ProgressView().tint(CherryTheme.pink).padding(.top, 60)
                } else if let error, conversations.isEmpty {
                    emptyState("wifi.exclamationmark", "Нет соединения", error)
                } else if filteredConversations.isEmpty {
                    emptyState("bubble.left.and.bubble.right", "Пока тихо", "Найди человека во вкладке «Люди» и начни разговор.")
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredConversations) { conversation in
                            NavigationLink(value: conversation) {
                                conversationCell(conversation)
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 16).padding(.bottom, 18)
                }
            }
            .refreshable { await refreshAll() }
        }
    }

    private var filteredConversations: [CherryAPI.Conversation] {
        conversations.filter {
            let other = $0.members.filter { $0.id != user?.id }
            let title = $0.title ?? other.first?.displayName ?? other.first?.username ?? ""
            return search.isEmpty || title.localizedCaseInsensitiveContains(search) || other.contains { $0.username.localizedCaseInsensitiveContains(search) }
        }
    }

    private func conversationCell(_ conversation: CherryAPI.Conversation) -> some View {
        let other = (conversation.members ?? []).first { $0.id != user?.id }
        let title = conversation.title ?? other?.displayName ?? other?.username ?? "Групповой чат"
        return HStack(spacing: 13) {
            AvatarView(name: title, url: nil, size: 55)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                Text(other.map { "@\($0.username)" } ?? "\((conversation.members ?? []).count) участника")
                    .font(.system(size: 13)).foregroundStyle(CherryTheme.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(CherryTheme.muted)
        }
        .padding(13).background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(CherryTheme.line, lineWidth: 1))
    }

    private var settingsScreen: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let user {
                    VStack(spacing: 12) {
                        AvatarView(name: user.displayName, url: user.avatarUrl, size: 88)
                        Text(user.displayName).font(.system(size: 23, weight: .bold)).foregroundStyle(.white)
                        Text("@\(user.username)").font(.system(size: 14, weight: .medium)).foregroundStyle(CherryTheme.pink)
                        if let bio = user.bio, !bio.isEmpty { Text(bio).font(.system(size: 14)).foregroundStyle(CherryTheme.muted) }
                    }.frame(maxWidth: .infinity).padding(.vertical, 28)
                    .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(CherryTheme.line, lineWidth: 1))
                }
                Button {
                    token = ""; user = nil; conversations = []
                } label: {
                    Label("Выйти из аккаунта", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(CherryTheme.pink)
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                }
                Text("Cherrygram · независимый мессенджер")
                    .font(.system(size: 11)).foregroundStyle(CherryTheme.muted).padding(.top, 10)
            }.padding(20)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButton("bubble.left.and.bubble.right.fill", "Чаты", 0)
            tabButton("person.2.fill", "Люди", 1)
            tabButton("person.crop.circle.fill", "Профиль", 2)
        }
        .padding(.top, 11).padding(.bottom, 7)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(CherryTheme.line).frame(height: 1) }
    }

    private func tabButton(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.18)) { selectedTab = index } } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold))
            }.foregroundStyle(selectedTab == index ? CherryTheme.pink : CherryTheme.muted)
                .frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func emptyState(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 36, weight: .light)).foregroundStyle(CherryTheme.pink)
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
            Text(subtitle).font(.system(size: 14)).foregroundStyle(CherryTheme.muted).multilineTextAlignment(.center).padding(.horizontal, 30)
        }.frame(maxWidth: .infinity).padding(.top, 70)
    }

    @MainActor
    private func refreshAll() async {
        guard !token.isEmpty else { return }
        loading = true
        defer { loading = false }
        do {
            async let chats = CherryAPI.conversations(token: token)
            async let profile = CherryAPI.me(token: token)
            conversations = try await chats
            user = try await profile
            error = nil
        } catch {
            self.error = error.localizedDescription
            if (error as? CherryAPI.APIError)?.status == 401 { token = ""; user = nil }
        }
    }
}

private struct AuthView: View {
    let onAuthenticated: (CherryAPI.User, String) -> Void
    @State private var registering = false
    @State private var username = ""
    @State private var displayName = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Field?
    private enum Field { case name, username, password }

    var body: some View {
        ZStack {
            CherryTheme.background.ignoresSafeArea()
            Circle().fill(CherryTheme.pink.opacity(0.13)).frame(width: 280).blur(radius: 80).offset(x: 150, y: -300)
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Spacer(minLength: 48)
                        ZStack {
                            RoundedRectangle(cornerRadius: 28).fill(CherryTheme.gradient).frame(width: 78, height: 78)
                                .shadow(color: CherryTheme.pink.opacity(0.28), radius: 24, y: 8)
                            Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 31, weight: .semibold)).foregroundStyle(.white)
                        }
                        Text("CHERRYGRAM").font(.system(size: 12, weight: .heavy, design: .rounded)).tracking(3.2).foregroundStyle(CherryTheme.pink).padding(.top, 23)
                        Text(registering ? "Создай свой аккаунт" : "С возвращением")
                            .font(.system(size: 29, weight: .bold, design: .rounded)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 9)
                        Text("Твоё пространство для общения.")
                            .font(.system(size: 14)).foregroundStyle(CherryTheme.muted).padding(.top, 7)
                        VStack(spacing: 12) {
                            if registering {
                                authInput("Имя для профиля", icon: "person", text: $displayName, field: .name)
                                    .id("displayName")
                            }
                            authInput("@username", icon: "at", text: $username, field: .username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textContentType(.username)
                                .id("username")
                            HStack(spacing: 11) {
                                Image(systemName: "lock").foregroundStyle(CherryTheme.muted).frame(width: 20)
                                SecureField("Пароль · минимум 10 символов", text: $password)
                                    .textContentType(registering ? .newPassword : .password)
                                    .textInputAutocapitalization(.never)
                                    .focused($focused, equals: .password)
                                    .submitLabel(.go)
                                    .onSubmit { Task { await submit() } }
                            }
                            .padding(.horizontal, 16).frame(height: 56)
                            .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(CherryTheme.line, lineWidth: 1))
                            .id("password")
                        }.padding(.top, 30)
                        if let error {
                            Text(error).font(.system(size: 13, weight: .medium)).foregroundStyle(Color(red: 1, green: 0.48, blue: 0.58))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(13)
                                .background(CherryTheme.pink.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
                                .padding(.top, 13)
                        }
                        Button { Task { await submit() } } label: {
                            HStack(spacing: 9) {
                                if busy { ProgressView().tint(.white) }
                                Text(registering ? "Создать аккаунт" : "Войти")
                                    .font(.system(size: 16, weight: .bold))
                            }
                            .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 56)
                            .background(CherryTheme.gradient, in: RoundedRectangle(cornerRadius: 17))
                        }
                        .disabled(busy || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty || (registering && displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                        .opacity(busy ? 0.7 : 1).padding(.top, 18)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                registering.toggle(); error = nil; focused = nil
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(registering ? "Уже есть аккаунт?" : "Впервые в Cherrygram?")
                                    .foregroundStyle(CherryTheme.muted)
                                Text(registering ? "Войти" : "Создать аккаунт")
                                    .foregroundStyle(.white).fontWeight(.bold)
                            }.font(.system(size: 14))
                        }.padding(.top, 22)
                        Text("Независимый мессенджер").font(.system(size: 11)).foregroundStyle(CherryTheme.muted).padding(.top, 36).padding(.bottom, 28)
                    }.padding(.horizontal, 25)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: focused) { _, field in
                    guard let field else { return }
                    let target = field == .name ? "displayName" : field == .username ? "username" : "password"
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(target, anchor: .center) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focused != nil {
                HStack {
                    Spacer()
                    Button("Готово") { focused = nil }.font(.system(size: 15, weight: .semibold)).foregroundStyle(CherryTheme.pink)
                }.padding(.horizontal, 22).padding(.vertical, 9).background(.ultraThinMaterial)
            }
        }
    }

    private func authInput(_ placeholder: String, icon: String, text: Binding<String>, field: Field) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).foregroundStyle(CherryTheme.muted).frame(width: 20)
            TextField(placeholder, text: text)
                .foregroundStyle(.white).focused($focused, equals: field)
                .submitLabel(field == .name ? .next : .next)
                .onSubmit { focused = field == .name ? .username : .password }
        }
        .padding(.horizontal, 16).frame(height: 56)
        .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(CherryTheme.line, lineWidth: 1))
    }

    @MainActor
    private func submit() async {
        guard !busy else { return }
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "@", with: "").lowercased()
        busy = true; error = nil
        defer { busy = false }
        do {
            let result: CherryAPI.AuthResponse
            if registering {
                do {
                    result = try await CherryAPI.register(username: cleanUsername, password: password, displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines))
                } catch let apiError as CherryAPI.APIError where apiError.status == 409 {
                    // A previous registration may already have created this account.
                    do {
                        result = try await CherryAPI.login(username: cleanUsername, password: password)
                    } catch {
                        throw CherryAPI.APIError.server("Этот @\(cleanUsername) уже зарегистрирован. Попробуй войти с паролем, который использовала при первой регистрации.", 409)
                    }
                }
            } else {
                result = try await CherryAPI.login(username: cleanUsername, password: password)
            }
            onAuthenticated(result.user, result.token)
        } catch {
            if let api = error as? CherryAPI.APIError, api.status == 400 {
                self.error = "Проверь данные: ник — 3–24 символа (латиница, цифры и _), пароль — минимум 10 символов."
            } else {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct ContactsView: View {
    let token: String
    let onOpen: (CherryAPI.Conversation) -> Void
    @State private var query = ""
    @State private var users: [CherryAPI.User] = []
    @State private var busy = false
    @State private var openingId: String?
    @State private var error: String?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 15) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(CherryTheme.muted)
                TextField("Найти по имени или @нику", text: $query)
                    .foregroundStyle(.white).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($searchFocused)
                    .onChange(of: query) { _, value in Task { await search(value) } }
            }.padding(.horizontal, 15).frame(height: 50)
                .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(CherryTheme.line, lineWidth: 1))
                .padding(.horizontal, 20)

            ScrollView {
                if busy && users.isEmpty {
                    ProgressView().tint(CherryTheme.pink).padding(.top, 45)
                } else if let error {
                    Text(error).font(.system(size: 13)).foregroundStyle(CherryTheme.pink).padding(.top, 30)
                } else if query.count < 2 {
                    VStack(spacing: 12) {
                        Image(systemName: "person.2.wave.2").font(.system(size: 38, weight: .light)).foregroundStyle(CherryTheme.pink)
                        Text("Найди своих людей").font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                        Text("Введи минимум 2 символа имени или ника.").font(.system(size: 13)).foregroundStyle(CherryTheme.muted)
                    }.frame(maxWidth: .infinity).padding(.top, 65)
                } else if users.isEmpty && !busy {
                    Text("Никого не нашли. Проверь написание ника.")
                        .font(.system(size: 14)).foregroundStyle(CherryTheme.muted).padding(.top, 35)
                } else {
                    LazyVStack(spacing: 9) {
                        ForEach(users) { person in
                            HStack(spacing: 12) {
                                AvatarView(name: person.displayName, url: person.avatarUrl, size: 48)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(person.displayName).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                                    Text("@\(person.username)").font(.system(size: 12)).foregroundStyle(CherryTheme.muted)
                                }
                                Spacer()
                                Button {
                                    Task { await openChat(with: person) }
                                } label: {
                                    if openingId == person.id { ProgressView().tint(.white).frame(width: 42, height: 38) }
                                    else { Image(systemName: "paperplane.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).frame(width: 42, height: 38).background(CherryTheme.gradient, in: RoundedRectangle(cornerRadius: 13)) }
                                }.disabled(openingId != nil)
                            }.padding(12).background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 17))
                                .overlay(RoundedRectangle(cornerRadius: 17).stroke(CherryTheme.line, lineWidth: 1))
                        }
                    }.padding(.horizontal, 18)
                }
            }.scrollDismissesKeyboard(.interactively)
        }
    }

    @MainActor
    private func search(_ value: String) async {
        let q = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "@", with: "")
        guard q.count >= 2 else { users = []; error = nil; return }
        do { users = try await CherryAPI.searchUsers(token: token, query: q); error = nil }
        catch { self.error = error.localizedDescription }
    }

    @MainActor
    private func openChat(with person: CherryAPI.User) async {
        openingId = person.id
        defer { openingId = nil }
        do {
            let conversation = try await CherryAPI.createConversation(token: token, memberId: person.id)
            searchFocused = false
            onOpen(conversation)
        } catch { error = error.localizedDescription }
    }
}

private struct ConversationView: View {
    let token: String
    let currentUser: CherryAPI.User
    let conversation: CherryAPI.Conversation
    @State private var messages: [CherryAPI.Message] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?
    @FocusState private var inputFocused: Bool
    @State private var didLoad = false

    private var chatTitle: String {
        conversation.title ?? (conversation.members ?? []).first(where: { $0.id != currentUser.id })?.displayName ?? "Чат"
    }

    var body: some View {
        ZStack {
            CherryTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 11) {
                            if messages.isEmpty && didLoad {
                                Text("Это начало вашей истории ✨").font(.system(size: 13)).foregroundStyle(CherryTheme.muted).padding(.top, 40)
                            }
                            ForEach(messages) { message in
                                messageBubble(message)
                                    .id(message.id)
                            }
                        }.padding(.horizontal, 15).padding(.vertical, 18)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if let error {
                    Text(error).font(.system(size: 12)).foregroundStyle(CherryTheme.pink).padding(.horizontal, 15).padding(.bottom, 5)
                }
                composer
            }
        }
        .navigationTitle(chatTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await loadMessages() }
    }

    private func messageBubble(_ message: CherryAPI.Message) -> some View {
        let mine = message.senderId == currentUser.id
        return HStack {
            if mine { Spacer(minLength: 54) }
            VStack(alignment: .leading, spacing: 4) {
                if !mine, let name = message.displayName {
                    Text(name).font(.system(size: 11, weight: .bold)).foregroundStyle(CherryTheme.pink)
                }
                Text(message.body).font(.system(size: 15)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(mine ? CherryTheme.rose : CherryTheme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(mine ? Color.white.opacity(0.08) : CherryTheme.line, lineWidth: 1))
            if !mine { Spacer(minLength: 54) }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Сообщение…", text: $draft, axis: .vertical)
                .lineLimit(1...5).focused($inputFocused).submitLabel(.send)
                .onSubmit { Task { await sendMessage() } }
                .padding(.horizontal, 15).padding(.vertical, 12)
                .foregroundStyle(.white)
                .background(CherryTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(CherryTheme.line, lineWidth: 1))
            Button { Task { await sendMessage() } } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46).background(CherryTheme.gradient, in: Circle())
            }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                .opacity(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(CherryTheme.line).frame(height: 1) }
    }

    @MainActor
    private func loadMessages() async {
        do { messages = try await CherryAPI.messages(token: token, id: conversation.id); didLoad = true }
        catch { self.error = error.localizedDescription; didLoad = true }
    }

    @MainActor
    private func sendMessage() async {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !sending else { return }
        sending = true
        do {
            let message = try await CherryAPI.send(token: token, id: conversation.id, body: value)
            messages.append(message); draft = ""; error = nil
        } catch { self.error = error.localizedDescription }
        sending = false
    }
}

private struct AvatarView: View {
    let name: String
    let url: String?
    let size: CGFloat
    private var initial: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased() }
    var body: some View {
        ZStack {
            Circle().fill(CherryTheme.gradient)
            if let url, let imageURL = URL(string: url) {
                AsyncImage(url: imageURL) { image in image.resizable().scaledToFill() } placeholder: {
                    Text(initial).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(.white)
                }.frame(width: size, height: size).clipShape(Circle())
            } else {
                Text(initial.isEmpty ? "C" : initial).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(.white)
            }
        }.frame(width: size, height: size).clipShape(Circle())
    }
}
