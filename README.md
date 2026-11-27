# HTML2Video (iOS `.ipa` & TrollStore `.tipa`)

Ứng dụng iOS thuần (`arm64`, iOS 14.0+) chuyển đổi trực tiếp tệp **`.html`**, gói **`.zip` (HTML + CSS + JS + ảnh)**, **mã HTML dán trực tiếp** hoặc **URL trang web** thành video **H.264 `.mp4`** ngay trên iPhone và iPad.

## Tính năng chính
- **4 Nguồn nạp HTML linh hoạt**:
  - Chọn tệp `.html` / `.htm` hoặc gói `.zip` chứa toàn bộ thư mục web từ ứng dụng **Tệp (Files)** / chia sẻ trực tiếp từ Zalo, Telegram.
  - Trình soạn & dán mã HTML/CSS/JS trực tiếp kèm xem trước thời gian thực.
  - Nhập địa chỉ URL trực tuyến (`https://...`).
  - Tích hợp sẵn 4 mẫu HTML động (Canvas 60 FPS, Slide thuyết trình, Biểu đồ động, Tài liệu dài cuộn tự động).
- **2 Cơ chế kết xuất khung hình**:
  - **Khóa từng Frame (Deterministic Clock — Mặc định)**: Điều khiển đồng hồ ảo `performance.now`, `requestAnimationFrame`, `setTimeout`, CSS `@keyframes` / Web Animations API và SVG theo từng mili-giây chính xác, đảm bảo video đầu ra đạt chuẩn 24/30/60 FPS mượt tuyệt đối, không rớt khung hình.
  - **Thời gian thực (Live)**: Ghi theo thời gian thực cho các trang tương tác trực tiếp.
- **Chế độ Cuộn mượt đầu → cuối trang (Auto-Scroll)**: Phù hợp để chuyển các trang báo cáo, hội thoại, tài liệu HTML dài thành video lướt mượt mà.
- **Độ phân giải chuẩn**: `1080×1920` (9:16 TikTok/Reels), `1920×1080` (16:9 YouTube/PC), `1080×1080` (1:1 Vuông), `720×1280` (HD Nhanh).
- **Lưu vào Thư viện Ảnh (Photos)** hoặc **Chia sẻ / Lưu vào Tệp** ngay sau khi xuất.

## Cài đặt trên iOS
- **`dist/HTML2Video.ipa`**: Dành cho **ESign, Feather, Sideloadly, AltStore, Scarlet, KravaSign, LiveContainer**.
- **`dist/HTML2Video.tipa`**: Dành riêng cho **TrollStore**.

## Biên dịch tự động qua GitHub Actions
Workflow `.github/workflows/build_ipa.yml` tự động biên dịch trên runner `macos-latest` bằng `xcrun --sdk iphoneos clang++`, kiểm tra nhị phân `arm64` Mach-O và phát hành gói `HTML2Video.ipa` + `HTML2Video.tipa` lên cả **Actions Artifacts** lẫn **GitHub Releases**.
