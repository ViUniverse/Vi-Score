<img src="docs/images/bia.webp" alt="Vi-Score: nói là có điểm. Bảng điểm tiếng Việt, không cần mạng.">

Vi-Score ghi điểm khi chơi game với bạn bè. Bạn gọi tên và số điểm bằng tiếng Việt, app cộng trừ rồi đọc lại kết quả. Mọi xử lý giọng nói chạy ngay trên điện thoại.

> App đang phát triển, ưu tiên Android và chạy được cả trên iPhone. Ảnh dưới đây chụp trên iPhone ảo với giọng máy; app chưa được thử kỹ trên điện thoại thật.

## Dùng thế nào

<table>
<tr>
<td width="42%"><img src="docs/images/demo.webp" alt="Ảnh động: nói lệnh, chữ hiện dần, điểm tự đổi, rồi bật nghe suốt ván"></td>
<td>

**1. Bấm Nói, rồi nói lệnh**

"Linh cộng năm, Nam trừ hai." Chữ hiện ngay trong lúc bạn nói. Nghe đủ lệnh thì app tự ghi, không cần bấm lại.

**2. Hoặc bật Suốt ván để khỏi chạm máy**

Đặt điện thoại giữa bàn và gọi "Bảng điểm ơi, Trang cộng mười hai". Câu nào không có "Bảng điểm ơi" thì app bỏ qua.

**3. Ghi nhầm thì bấm Hoàn tác**

Một lần bấm huỷ cả câu vừa nói, dù câu đó đổi điểm của mấy người.

</td>
</tr>
</table>

## Các câu lệnh

| Bạn nói | App làm |
|---|---|
| "Linh cộng năm" | Cộng 5 điểm cho Linh |
| "Linh cộng mười, Nam trừ hai" | Đổi điểm nhiều người trong một câu |
| "Cộng cho tôi năm điểm" | Cộng cho bạn. Lần đầu app hỏi "tôi" là ai rồi nhớ |
| "Cả bàn trừ hai", "Nam và Hùng cộng năm" | Đổi điểm cả nhóm một lần |
| "Nam cộng sáu, còn lại trừ hai" | Những người chưa nhắc tên đều bị trừ 2 |
| "Hùng trả Nam năm điểm" | Trừ Hùng 5, cộng Nam 5 |
| "Nhầm, Nam cộng sáu" | Huỷ câu vừa ghi rồi ghi câu mới |
| "Tổng điểm" | Đọc điểm của mọi người |
| "Hoàn tác" | Huỷ câu lệnh gần nhất |
| "Ván mới" | Đưa điểm về 0, bắt đầu ván sau |
| "Đúng" hoặc "Không phải" | Trả lời khi app hỏi lại |

Nghe chưa chắc tên hoặc số thì app hỏi lại trước khi ghi. Ví dụ nghe thành "vùng cộng chín" thì app hỏi "Hùng +9?". Bạn trả lời "đúng" ba lần thì lần sau app ghi luôn. Câu có phần không hiểu thì app không ghi phần nào.

## Màn hình

<table>
<tr>
<td width="25%"><img src="docs/images/dang-nghe.webp" alt="Đang nghe, chữ hiện theo lời nói"></td>
<td width="25%"><img src="docs/images/hoan-tac.webp" alt="Đã ghi điểm, có nút Hoàn tác cạnh kết quả"></td>
<td width="25%"><img src="docs/images/sau-nguoi.webp" alt="Bảng điểm sáu người chia hai cột"></td>
<td width="25%"><img src="docs/images/toi.webp" alt="Bảng điểm ở giao diện tối"></td>
</tr>
<tr align="center">
<td>Chữ hiện khi đang nói</td>
<td>Kết quả và Hoàn tác</td>
<td>Đông người thì chia hai cột</td>
<td>Giao diện tối</td>
</tr>
</table>

### Lần đầu mở app

<table>
<tr>
<td width="25%"><img src="docs/images/chao.webp" alt="Màn chào"></td>
<td width="25%"><img src="docs/images/nguoi-choi.webp" alt="Thêm người chơi"></td>
<td width="25%"><img src="docs/images/micro.webp" alt="Xin quyền micro"></td>
<td width="25%"><img src="docs/images/giong.webp" alt="Chọn chỉ nghe giọng mình"></td>
</tr>
<tr align="center">
<td>1. Chào</td>
<td>2. Thêm người chơi</td>
<td>3. Cho phép micro</td>
<td>4. Học giọng bạn, bỏ qua được</td>
</tr>
</table>

## App hiểu lời nói ra sao

```mermaid
flowchart TD
  mic(["Micro: 'Bảng điểm ơi, Linh cộng năm'"]) --> text[Cắt câu và chuyển thành chữ]
  text --> wake{Có gọi<br/>Bảng điểm ơi?}
  wake -- Có --> owner{Đúng giọng<br/>chủ máy?}
  wake -- Không --> skip([Bỏ qua])
  owner -- Không --> skip
  owner -- Có --> parse[Tách tên và số,<br/>đoán tên theo âm]
  parse -- Rõ --> score([Ghi điểm và đọc lại])
  parse -- Chưa chắc --> ask([Hỏi lại])
```

- **Bấm Nói** thì không cần gọi "Bảng điểm ơi". Bước so giọng chỉ chạy khi bạn bật "Chỉ nghe giọng tôi".
- **Riêng tư:** âm thanh không được lưu và không gửi đi đâu. Mẫu giọng của bạn chỉ nằm trong máy.
- **"Chỉ nghe giọng tôi" không phải khoá bảo mật.** Ngưỡng so giọng mới đo bằng giọng máy, cần chỉnh lại theo giọng thật.
- **Nghe suốt ván:** Android nghe tiếp khi bạn chuyển app và luôn hiện thông báo. iPhone chỉ nghe khi app đang mở.

## Chạy thử

Cần Flutter có Dart 3.11.5 trở lên. Bản iPhone cần iOS 15 trở lên.

```bash
tool/fetch_speech_model.sh   # chạy một lần, tải model khoảng 90 MB
flutter pub get
flutter run
```

Kiểm thử bằng `flutter test`. Để build cho iPhone ảo trên máy Apple silicon:

```bash
FLUTTER_XCODE_ARCHS=arm64 flutter build ios --simulator --debug
```

## Cấu trúc code

| Thư mục | Việc |
|---|---|
| `lib/command/` | Hiểu lệnh và đọc số tiếng Việt, không phụ thuộc Flutter |
| `lib/data/` | Lưu điểm trong SQLite theo nhật ký sự kiện |
| `lib/speech/` | Ghi âm, nhận dạng bằng [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx), so giọng, đọc kết quả |
| `lib/game_controller.dart` | Nối lệnh, dữ liệu và màn hình |
| `lib/ui/` | Màn hình và hiệu ứng |
| `shaders/`, `ios/Runner/AppDelegate.swift` | Hiệu ứng kính: từ iOS 26 dùng Liquid Glass của hệ thống, máy khác dùng shader |
| `tool/` | Tải model, vẽ biểu tượng app |

<details>
<summary>Ghi chú kỹ thuật</summary>

- Model nhận dạng không phải loại streaming, nên app dịch lại đoạn đang nói khoảng 4 lần mỗi giây để hiện chữ. Điểm chỉ ghi theo bản dịch cuối.
- Ngưỡng so giọng nằm ở `lib/speech/owner_voice.dart`.
- `assets/speech/bpe.vocab` sinh từ `bpe.model` của model bằng sentencepiece, mỗi dòng gồm token và điểm. Đổi model thì phải sinh lại.

</details>

## Giấy phép

Code của Vi-Score dùng [giấy phép MIT](LICENSE). Các model giọng nói giữ giấy phép riêng của tác giả (Apache 2.0 và MIT), ghi trong [NOTICE.txt](assets/speech/NOTICE.txt).
