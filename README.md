# Vi-Score

App ghi điểm khi chơi game với bạn bè bằng khẩu lệnh tiếng Việt, ưu tiên Android, chạy offline.

Hiện có: người chơi, bảng điểm, hoàn tác, ván mới, lưu trên máy, nói lệnh bằng nút bấm hoặc gọi "Bảng điểm ơi", chỉ nghe giọng chủ máy, và đọc lại điểm. Mọi xử lý giọng nói chạy ngay trên máy. Chưa có: vẫy tay đánh thức, nhận dạng online.

## Lệnh

| Lệnh | Ví dụ |
|---|---|
| `[tên] cộng/trừ [số]` | "Linh cộng năm", "Linh cộng mười, Nam trừ hai" |
| Hoàn tác cả câu lệnh gần nhất | "hoàn tác" |
| Đọc điểm | "tổng điểm" |
| Ván mới | "ván mới" |
| Trả lời khi app hỏi lại | "đúng", "không phải" |

Câu có phần chưa rõ thì không ghi phần nào. Tên hoặc số phải đoán thì app hỏi lại trước khi ghi.

## Giọng nói

- **Chữ hiện trong lúc nói**: model không phải loại streaming, nên app dịch lại đoạn đang nói khoảng 4 lần mỗi giây để hiện chữ. Điểm chỉ ghi theo bản dịch cuối, khi đã nói xong.
- **Nghe suốt ván**: micro mở liên tục, app chỉ xử lý câu có "Bảng điểm ơi". Android giữ micro bằng dịch vụ nền kèm thông báo; iOS chỉ nghe khi app đang mở.
- **Chỉ nghe giọng tôi**: đọc 8 câu mẫu, app so dấu giọng của mỗi lệnh với mẫu. Dấu giọng lưu trong vùng riêng của app và không được sao lưu lên mạng. Đây không phải khoá bảo mật.
- Ngưỡng so giọng ở `lib/speech/owner_voice.dart`, đo bằng giọng máy, cần chỉnh lại theo giọng thật.

## Chạy

```bash
tool/fetch_speech_model.sh   # một lần, tải model 90 MB
flutter pub get
flutter test
flutter run
```

Cần iOS 15 trở lên. Build cho iPhone ảo trên máy Apple silicon: `FLUTTER_XCODE_ARCHS=arm64 flutter build ios --simulator --debug`.

## Cấu trúc

- `lib/command/`: hiểu lệnh và đọc số tiếng Việt, không phụ thuộc Flutter
- `lib/data/`: SQLite, lưu điểm theo nhật ký sự kiện
- `lib/speech/`: ghi âm, nhận dạng bằng sherpa-onnx, đọc phản hồi
- `lib/game_controller.dart`: nối lệnh, dữ liệu và màn hình
- `lib/ui/`: màn hình, theo phong cách Liquid Glass của Apple; iOS 26 trở lên dùng kính thật của hệ thống (`ios/Runner/AppDelegate.swift`), máy khác vẽ bằng `shaders/glass.frag`
- `tool/make_icons.swift`: vẽ biểu tượng app

`assets/speech/bpe.vocab` sinh từ `bpe.model` của model bằng sentencepiece, mỗi dòng gồm token và điểm. Đổi model thì phải sinh lại.
