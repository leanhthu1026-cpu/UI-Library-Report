# Bản ghép: UI của Member A + Firebase

Mở `LibraryManagement.xcodeproj` (Xcode 26+), chờ Xcode tải Firebase, chọn iPhone simulator, bấm ⌘R.

So với repo nhóm (commit 7ea940e):
- Thêm `LibraryManagement/MemberA-UI`: giao diện, không đụng tới Firebase
- Thêm `LibraryManagement/MemberA-Connect`: đăng nhập và đọc Firestore. Ghi thì gọi `LibraryService` của Member B
- Sửa `ContentView.swift`: mở giao diện mới thay cho màn hình demo
- `MemberB` và `MyApp.swift` giữ nguyên

Xem bằng dữ liệu mẫu: trong `ContentView.swift` đổi `RootView(backend: FirebaseBackend())` thành `RootView()`.
