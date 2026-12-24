import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Nối UI của Member A với Firebase. Phần ĐỌC nằm ở đây, phần GHI dùng LibraryService của Member B.
final class FirebaseBackend: LibraryBackend {
    private var db: Firestore { Firestore.firestore() }
    private let readMailsKey = "library.readMails"

    // MARK: Đăng nhập

    func signIn(email: String, password: String) async throws -> Person {
        let uid: String
        do {
            let clean = email.trimmingCharacters(in: .whitespacesAndNewlines)
            uid = try await Auth.auth().signIn(withEmail: clean, password: password).user.uid
        } catch {
            throw signInProblem(error)
        }

        let profile = try await db.document("users/" + uid).getDocument(source: .server)
        guard profile.exists else {
            throw SignInProblem.server(t("This account has no profile in Firestore yet (users/\(uid)).",
                                         "Tài khoản này chưa có hồ sơ trong Firestore (users/\(uid))."))
        }
        let user = try profile.data(as: UserRow.self)
        guard user.active, let role = AppRole(rawValue: user.role) else {
            throw SignInProblem.server(t("This account is turned off.", "Tài khoản này đang bị khóa."))
        }
        guard role == .borrower else {
            return Person(id: role.rawValue, name: user.displayName ?? role.label, email: email, role: role, accountID: uid)
        }
        guard let borrowerID = user.borrowerId else {
            throw SignInProblem.server(t("This account is not linked to a borrower.",
                                         "Tài khoản này chưa gắn với người mượn nào."))
        }
        let borrower = try await db.document("borrowers/" + borrowerID).getDocument(source: .server)
        let name = borrower.data()?["displayName"] as? String ?? user.displayName ?? borrowerID
        return Person(id: borrowerID, name: name, email: email, role: role, accountID: uid)
    }

    func signOut() { try? Auth.auth().signOut() }

    private func signInProblem(_ error: any Error) -> SignInProblem {
        switch AuthErrorCode(rawValue: (error as NSError).code) {
        case .userNotFound: .unknownEmail
        case .wrongPassword: .wrongPassword
        case .invalidCredential, .invalidEmail: .wrongEmailOrPassword
        case .networkError: .noConnection
        default: .server(error.localizedDescription)
        }
    }

    // MARK: Đọc

    func load(for person: Person) async throws -> LibrarySnapshot {
        var rows = FirestoreRows()
        rows.books = try await read(db.collection("books"))
        rows.authors = try await read(db.collection("authors"))
        rows.categories = try await read(db.collection("categories"))
        rows.policy = try await db.document("settings/default").getDocument(source: .server).data(as: LoanPolicy.self)

        // Rules chỉ cho người mượn đọc cuốn có sẵn và giao dịch của chính họ.
        let isBorrower = person.role == .borrower
        let copies = db.collection("copies")
        rows.copies = try await read(isBorrower ? copies.whereField("status", isEqualTo: "AVAILABLE") : copies)
        if !isBorrower { rows.borrowers = try await read(db.collection("borrowers")) }

        func mine(_ name: String) -> Query {
            let collection = db.collection(name)
            return isBorrower ? collection.whereField("borrowerId", isEqualTo: person.id) : collection
        }
        rows.requests = try await read(mine("borrowRequests"))
        rows.items = try await read(mine("loanItems"))
        rows.tickets = try await read(mine("loanTickets"))
        rows.fines = try await read(mine("fines"))
        rows.payments = try await read(mine("finePayments"))

        var snapshot = rows.snapshot(for: person, readMails: readMails)
        if isBorrower { snapshot.people = [person] }
        return snapshot
    }

    private func read<Row: LMSRow>(_ query: Query) async throws -> [Row] {
        try await query.getDocuments(source: .server).documents.map { document in
            var row = try document.data(as: Row.self)
            row.documentID = document.documentID
            return row
        }
    }

    // MARK: Ghi

    func job(for change: LibraryChange, by person: Person) -> LibraryJob {
        // Tạo LoanCommand đúng một lần. Thử lại dùng cùng mã nên LibraryService nhận ra lệnh đã ghi.
        let command = LoanCommand(uid: person.accountID, action: action(for: change, by: person))
        return {
            try await LibraryService(uid: person.accountID).execute(command)
        }
    }

    private func action(for change: LibraryChange, by person: Person) -> LoanAction {
        switch change {
        case .submit(let bookIDs):
            .submit(borrower: person.id, books: bookIDs)
        case .cancel(let request):
            .decide(request: request.id, decision: .cancel, reason: nil)
        case .approve(let request):
            .decide(request: request.id, decision: .approve, reason: nil)
        case .reject(let request, let reason):
            .decide(request: request.id, decision: .reject, reason: reason)
        case .handOver(let request, let copyIDs):
            .checkout(borrower: request.personID, books: request.bookIDs, copies: copyIDs, request: request.id)
        case .renew(let loan):
            .renew(item: loan.id, expectedDue: LibraryDay.number(loan.dueDate))
        case .close(let loan, let ending, let reason):
            .close(items: [loan.id], mode: ending == .lost ? .lost : ending == .damaged ? .damaged : .clean,
                   reason: ending == .damaged ? reason : nil)
        }
    }

    func canRetry(_ error: any Error) -> Bool { !(error is LoanProblem) }

    // MARK: Lời nhắn đã đọc, chỉ nhớ trên máy này

    private var readMails: Set<String> { Set(UserDefaults.standard.stringArray(forKey: readMailsKey) ?? []) }

    func markRead(_ mail: LibraryMail) {
        UserDefaults.standard.set(Array(readMails.union([mail.id])), forKey: readMailsKey)
    }
}
