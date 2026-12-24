# Vi-Score

App ghi điểm khi chơi game với bạn bè bằng khẩu lệnh tiếng Việt, ưu tiên Android, chạy offline.

Hiện có: người chơi, bảng điểm, hoàn tác, ván mới, lưu trên máy, bấm nút để nói lệnh (nhận dạng ngay trên máy) và đọc lại điểm. Chưa có: vẫy tay đánh thức, tiếng bíp, nhận dạng online.

## Lệnh

| Lệnh | Ví dụ |
|---|---|
| `[tên] cộng/trừ [số]` | "Linh cộng năm", "Linh cộng mười, Nam trừ hai" |
| Hoàn tác | "hoàn tác" |
| Đọc điểm | "tổng điểm" |
| Ván mới | "ván mới" |
| Trả lời khi app hỏi lại | "đúng", "không phải" |

Câu có phần chưa rõ thì không ghi phần nào. Tên hoặc số phải đoán thì app hỏi lại trước khi ghi.

## Chạy

```bash
tool/fetch_speech_model.sh   # một lần, tải model 60 MB
flutter pub get
flutter test
flutter run
```

## Cấu trúc

- `lib/command/`: hiểu lệnh và đọc số tiếng Việt, không phụ thuộc Flutter
- `lib/data/`: SQLite, lưu điểm theo nhật ký sự kiện
- `lib/speech/`: ghi âm, nhận dạng bằng sherpa-onnx, đọc phản hồi
- `lib/game_controller.dart`: nối lệnh, dữ liệu và màn hình
- `lib/ui/`: màn hình

`assets/speech/bpe.vocab` sinh từ `bpe.model` của model bằng sentencepiece, mỗi dòng gồm token và điểm. Đổi model thì phải sinh lại.
