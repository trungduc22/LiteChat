# LiteChat 2.0 (iOS 10.0+)

Native Objective-C UIKit AI chat client tối ưu cho iPhone đời cũ (**iOS 10.3.3**, **iOS 12.4.1**) đến **iOS 18**.

## Tính năng chính
- **Google AI Studio Free Tier mặc định:** Sẵn preset **Gemini 4 Hydrogen (`gemini-4-hydrogen`)**, `gemini-3.8-flash`, `gemini-3.6-flash`, `gemini-3.5-flash-lite`, `gemma-4-31b-it`, `gemma-4-26b-a4b-it`.
- **Gemini 4 Thinking Level:** Hỗ trợ cấu hình `LOW` / `MEDIUM` / `HIGH` / `XHIGH` theo đúng REST schema (`thinkingConfig.thinkingLevel`) và hiển thị phần suy luận (`Suy luận`).
- **Tải danh sách model trực tiếp từ API:** Cập nhật model mới ngay trong Cài đặt hoặc nhập tay Model ID.
- **Đa nhà cung cấp:** Google AI Studio, OpenRouter, Groq, DeepSeek, OpenAI, Ollama LAN, Custom OpenAI-compatible.
- **Streaming SSE gốc bằng `NSURLSession` + không dùng WebView:** Gõ chữ mượt 60fps trên RAM 1–2 GB, hỗ trợ đính kèm ảnh nén, sao chép nhanh khối code.

## Gói cài đặt (GitHub Actions CI)
- `LiteChat-2.0.0-iOS10-14-rootful.deb` — Cho Cydia / Sileo / Zebra / Filza (rootful iOS 10–14).
- `LiteChat-2.0.0-iOS15-18-rootless.deb` — Cho Sileo rootless (`/var/jb`).
- `LiteChat-2.0.0-iOS10-18.ipa` — Cho TrollStore / AltStore / Sideloadly.
