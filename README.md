# Vi-Score

App ghi điểm khi chơi game với bạn bè bằng khẩu lệnh tiếng Việt, ưu tiên Android, chạy offline.

Hiện có: người chơi, bảng điểm, hoàn tác, ván mới, lưu trên máy, và phần hiểu lệnh (đang nhập bằng cách gõ). Chưa có: nghe giọng nói, vẫy tay đánh thức, đọc lại điểm.

## Lệnh

| Lệnh | Ví dụ |
|---|---|
| `[tên] cộng/trừ [số]` | "Linh cộng năm", "Linh cộng mười, Nam trừ hai" |
| Hoàn tác | "hoàn tác" |
| Đọc điểm | "tổng điểm" |
| Ván mới | "ván mới" |

Câu có phần chưa rõ thì không ghi phần nào. Tên hoặc số phải đoán thì app hỏi lại trước khi ghi.

## Chạy

```bash
flutter pub get
flutter test
flutter run
```

## Cấu trúc

- `lib/command/`: hiểu lệnh và đọc số tiếng Việt, không phụ thuộc Flutter
- `lib/data/`: SQLite, lưu điểm theo nhật ký sự kiện
- `lib/game_controller.dart`: nối lệnh, dữ liệu và màn hình
- `lib/ui/`: màn hình
