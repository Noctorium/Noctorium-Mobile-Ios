import SwiftUI

/// Somebody on Noctorium, as the account service says them, in the words every Noctorium says them in. Two people who
/// follow each other are friends.
struct Person: Decodable, Identifiable, Equatable {
    var username: String
    var name: String
    var avatarUrl: String?
    var `private`: Bool
    var following: Bool
    var followsYou: Bool
    var friends: Bool
    // From a profile that was opened: whether the rest may be seen, and the rest.
    var visible: Bool?
    var followers: Int?
    var followed: Int?

    var id: String { username }

    var line: String {
        let relation = friends ? " · Friends" : followsYou ? " · Follows you" : self.private ? " · Private" : ""
        return "@\(username)\(relation)"
    }

    var followLabel: String { following ? "Following" : followsYou ? "Follow back" : "Follow" }

    var about: String {
        if visible == false { return "This account is private. Follow each other to be friends and see the rest." }
        guard let followers else { return "" }
        return "\(followers) follower\(followers == 1 ? "" : "s") · follows \(followed ?? 0)"
    }
}

enum PeopleList: String, CaseIterable, Identifiable {
    case friends, followers, following
    var id: String { rawValue }

    var nobody: String {
        self == .friends ? "No friends yet. Follow somebody; when they follow you back, they are here." : "Nobody yet."
    }
}

extension Account {
    func findPeople(_ query: String) async -> Result<[Person], AccountProblem> {
        await people("/api/people?q=\(Self.escaped(query))")
    }

    func people(in list: PeopleList) async -> Result<[Person], AccountProblem> {
        await people("/api/people?list=\(list.rawValue)")
    }

    private func people(_ path: String) async -> Result<[Person], AccountProblem> {
        struct Reply: Decodable { var people: [Person] }
        return await ask(path, as: Reply.self).map(\.people)
    }

    /// One person; with an action (`follow`, `unfollow`, `remove`), after it.
    func person(_ username: String, _ action: String? = nil) async -> Result<Person, AccountProblem> {
        struct Reply: Decodable { var person: Person }
        let reply = await ask("/api/people/\(Self.escaped(username))", body: action.map { ["action": $0] }, as: Reply.self).map(\.person)
        if action != nil { await refresh() }
        return reply
    }

    private static func escaped(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }
}

/// People, in the account sheet: the username, who may see the profile, and finding and following others.
struct PeopleSections: View {
    @EnvironmentObject private var account: Account
    /// A change of the account, whose outcome the sheet says.
    var change: (String, [String: String]) -> Void

    @State private var username = ""
    @State private var query = ""
    @State private var list = PeopleList.friends
    @State private var found: [Person] = []
    @State private var opened: Person?
    @State private var loading = false
    @State private var problem: String?

    /// A letter is not a search.
    private var searching: Bool { query.trimmingCharacters(in: CharacterSet(charactersIn: " @")).count >= 2 }

    var body: some View {
        Section {
            TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                .task(id: account.username) { username = account.username ?? "" }
            Button("Save username") { change("username", ["username": username.trimmingCharacters(in: .whitespaces)]) }
            Toggle("Private profile", isOn: Binding(get: { account.isPrivate }, set: { change("privacy", ["private": $0 ? "true" : "false"]) }))
        } header: {
            Text("Username")
        } footer: {
            Text(account.isPrivate ? "Only friends see the rest of your profile. People can still find you." : "Public: everyone on Noctorium sees your profile.")
        }
        Section("People") {
            TextField("Find people by username or name", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled()
                .task(id: "\(searching ? query : "")|\(list.rawValue)") { await load() }
            if !searching {
                Picker("List", selection: $list) {
                    ForEach(PeopleList.allCases) { Text("\($0.rawValue.capitalized) \(account.people[$0.rawValue] ?? 0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if let problem { Text(problem).font(.footnote).foregroundStyle(.red) }
            if let opened { row(opened, opened: true) }
            ForEach(found) { row($0, opened: false) }
            if loading {
                ProgressView()
            } else if found.isEmpty, problem == nil {
                Text(searching ? "Nobody by that name." : list.nobody).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // Plain buttons, so that each in a form's row is pressed on its own.
    private func row(_ person: Person, opened: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                if opened { self.opened = nil } else { Task { take(await account.person(person.username)) { self.opened = $0 } } }
            } label: {
                HStack(spacing: 12) {
                    Artwork(url: person.avatarUrl.flatMap(URL.init(string:)), size: opened ? 56 : 40, corner: 28)
                    VStack(alignment: .leading) {
                        Text(person.name).font(.headline).lineLimit(1)
                        Text(person.line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        if opened, !person.about.isEmpty { Text(person.about).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Button(person.followLabel) { act(person, person.following ? "unfollow" : "follow") }.buttonStyle(.bordered)
                if opened, person.followsYou {
                    Button("Remove follower", role: .destructive) { act(person, "remove") }.buttonStyle(.borderless).font(.caption)
                }
            }
        }
    }

    private func load() async {
        loading = true
        found = []
        opened = nil
        problem = nil
        // A search waits for the typing to stop; typing on cancels it.
        if searching { try? await Task.sleep(nanoseconds: 300_000_000) }
        if Task.isCancelled { return }
        let reply = searching ? await account.findPeople(query) : await account.people(in: list)
        if Task.isCancelled { return }
        loading = false
        take(reply) { found = $0 }
    }

    private func act(_ person: Person, _ action: String) {
        Task {
            take(await account.person(person.username, action)) { now in
                if let at = found.firstIndex(where: { $0.id == now.id }) { found[at] = now }
                if opened?.id == now.id { opened = now }
            }
        }
    }

    private func take<T>(_ reply: Result<T, AccountProblem>, _ then: (T) -> Void) {
        switch reply {
        case .success(let value): problem = nil; then(value)
        case .failure(let why): problem = why.message
        }
    }
}
