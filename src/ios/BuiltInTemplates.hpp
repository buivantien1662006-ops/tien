// C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | Built-in HTML5/CSS3/Canvas Scenes
#pragma once

namespace rebase::html2video {

struct HtmlTemplateItem {
    const char* title;
    const char* subtitle;
    int recommendedWidth;
    int recommendedHeight;
    int recommendedFps;
    double recommendedDuration;
    bool autoScroll;
    const char* htmlSource;
};

inline constexpr const char* kTemplateNeonCyber = R"HTML(<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>Neon Cyber Intro</title>
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body {
    width: 100%; height: 100%; overflow: hidden;
    background: radial-gradient(circle at 50% 35%, #191d46 0%, #090b1a 65%, #04050c 100%);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", sans-serif;
    color: #fff;
  }
  canvas { position: absolute; inset: 0; width: 100%; height: 100%; }
  .center {
    position: relative; z-index: 2; height: 100%;
    display: flex; flex-direction: column; align-items: center; justify-content: center;
    padding: 32px; text-align: center;
  }
  .badge {
    padding: 8px 18px; border-radius: 999px;
    background: rgba(0, 229, 255, 0.14);
    border: 1px solid rgba(0, 229, 255, 0.55);
    color: #5ef2ff; font-weight: 700; font-size: 13px; letter-spacing: 2px;
    text-transform: uppercase;
    animation: pulseGlow 2s ease-in-out infinite alternate;
  }
  h1 {
    margin-top: 22px; font-size: 42px; line-height: 1.12; font-weight: 900;
    background: linear-gradient(135deg, #ffffff 0%, #68f0ff 50%, #9b7bff 100%);
    -webkit-background-clip: text; -webkit-text-fill-color: transparent;
    animation: titleFloat 3s ease-in-out infinite;
  }
  p {
    margin-top: 14px; font-size: 16px; line-height: 1.5;
    color: rgba(215, 228, 255, 0.82); max-width: 310px;
  }
  .bar-wrap {
    margin-top: 34px; width: 240px; height: 6px;
    background: rgba(255,255,255,0.12); border-radius: 99px; overflow: hidden;
  }
  .bar-fill {
    height: 100%; width: 0%;
    background: linear-gradient(90deg, #00e5ff, #7c5cff, #ff4ecd);
    animation: progressLoop 6s linear infinite;
  }
  @keyframes pulseGlow {
    from { box-shadow: 0 0 12px rgba(0,229,255,0.25); transform: scale(0.98); }
    to { box-shadow: 0 0 28px rgba(0,229,255,0.75); transform: scale(1.03); }
  }
  @keyframes titleFloat {
    0%, 100% { transform: translateY(0px); }
    50% { transform: translateY(-10px); }
  }
  @keyframes progressLoop {
    0% { width: 0%; }
    100% { width: 100%; }
  }
</style>
</head>
<body>
  <canvas id="fx"></canvas>
  <div class="center">
    <div class="badge">HTML → MP4 60FPS</div>
    <h1>REBASE<br/>VIDEO ENGINE</h1>
    <p>Kết xuất trực tiếp HTML, CSS Keyframes &amp; Canvas 2D thành video sắc nét trên iOS.</p>
    <div class="bar-wrap"><div class="bar-fill"></div></div>
  </div>
  <script>
    const canvas = document.getElementById('fx');
    const ctx = canvas.getContext('2d');
    let particles = [];
    function resize() {
      canvas.width = window.innerWidth * 2;
      canvas.height = window.innerHeight * 2;
    }
    window.addEventListener('resize', resize);
    resize();
    for (let i = 0; i < 48; i++) {
      particles.push({
        a: (i / 48) * Math.PI * 2,
        r: 90 + (i % 7) * 42,
        s: 0.6 + (i % 5) * 0.25,
        c: i % 2 === 0 ? '#00e5ff' : '#9b7bff'
      });
    }
    function render(now) {
      const t = (now || 0) * 0.001;
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      const cx = canvas.width * 0.5;
      const cy = canvas.height * 0.48;
      for (let i = 0; i < particles.length; i++) {
        const p = particles[i];
        const ang = p.a + t * p.s;
        const rad = p.r * 1.8 + Math.sin(t * 2 + i) * 24;
        const x = cx + Math.cos(ang) * rad;
        const y = cy + Math.sin(ang) * rad * 0.72;
        ctx.beginPath();
        ctx.arc(x, y, 5 + (i % 4) * 2, 0, Math.PI * 2);
        ctx.fillStyle = p.c;
        ctx.globalAlpha = 0.55 + 0.35 * Math.sin(t * 3 + i);
        ctx.fill();
      }
      requestAnimationFrame(render);
    }
    requestAnimationFrame(render);
  </script>
</body>
</html>)HTML";

inline constexpr const char* kTemplateSlideShow = R"HTML(<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>Kinetic Slide</title>
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    width: 100vw; height: 100vh; overflow: hidden;
    background: linear-gradient(145deg, #0f172a, #1e1b4b);
    font-family: -apple-system, BlinkMacSystemFont, sans-serif;
    color: #f8fafc; display: flex; align-items: center; justify-content: center;
  }
  .stage { width: 88%; max-width: 680px; }
  .card {
    background: rgba(255,255,255,0.07);
    border: 1px solid rgba(255,255,255,0.16);
    border-radius: 26px; padding: 28px;
    box-shadow: 0 24px 60px rgba(0,0,0,0.45);
  }
  .tag { color: #38bdf8; font-weight: 800; font-size: 13px; letter-spacing: 1.5px; }
  .headline {
    margin-top: 10px; font-size: 30px; font-weight: 800; line-height: 1.2;
  }
  .items { margin-top: 22px; display: flex; flex-direction: column; gap: 12px; }
  .row {
    display: flex; align-items: center; gap: 12px;
    padding: 14px 16px; border-radius: 16px;
    background: rgba(15, 23, 42, 0.65);
    border: 1px solid rgba(56, 189, 248, 0.25);
    opacity: 0; transform: translateX(-28px);
    animation: slideIn 0.8s cubic-bezier(0.2, 0.9, 0.2, 1) forwards;
  }
  .row:nth-child(1) { animation-delay: 0.3s; }
  .row:nth-child(2) { animation-delay: 1.2s; }
  .row:nth-child(3) { animation-delay: 2.1s; }
  .dot {
    width: 34px; height: 34px; border-radius: 10px;
    background: linear-gradient(135deg, #38bdf8, #818cf8);
    display: flex; align-items: center; justify-content: center;
    font-weight: 800; color: #0f172a; flex-shrink: 0;
  }
  @keyframes slideIn {
    to { opacity: 1; transform: translateX(0); }
  }
</style>
</head>
<body>
  <div class="stage">
    <div class="card">
      <div class="tag">BÁO CÁO NHANH</div>
      <div class="headline">3 Bước Xuất HTML Sang MP4</div>
      <div class="items">
        <div class="row"><div class="dot">01</div><div>Chọn tệp .html / .zip hoặc dán mã nguồn</div></div>
        <div class="row"><div class="dot">02</div><div>Chọn độ phân giải 1080p &amp; tốc độ 30/60 FPS</div></div>
        <div class="row"><div class="dot">03</div><div>Lưu thẳng vào Thư viện Ảnh iPhone</div></div>
      </div>
    </div>
  </div>
</body>
</html>)HTML";

inline constexpr const char* kTemplateDataChart = R"HTML(<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>Animated Chart</title>
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    width: 100vw; height: 100vh; overflow: hidden;
    background: #090d16; color: #e2e8f0;
    font-family: -apple-system, BlinkMacSystemFont, sans-serif;
    display: flex; flex-direction: column; justify-content: center; padding: 32px;
  }
  h2 { font-size: 26px; font-weight: 800; margin-bottom: 6px; color: #f8fafc; }
  .sub { font-size: 14px; color: #94a3b8; margin-bottom: 28px; }
  .chart { display: flex; flex-direction: column; gap: 18px; }
  .bar-group { display: flex; flex-direction: column; gap: 6px; }
  .label-line { display: flex; justify-content: space-between; font-size: 14px; font-weight: 700; }
  .track { height: 18px; background: #1e293b; border-radius: 99px; overflow: hidden; }
  .fill { height: 100%; border-radius: 99px; width: 0%; }
</style>
</head>
<body>
  <h2>Tăng Trưởng Quý IV</h2>
  <div class="sub">Mô phỏng biểu đồ động kết xuất trực tiếp ra MP4</div>
  <div class="chart" id="chart"></div>
  <script>
    const data = [
      { name: 'Tháng 09', target: 58, color: 'linear-gradient(90deg,#38bdf8,#60a5fa)' },
      { name: 'Tháng 10', target: 74, color: 'linear-gradient(90deg,#818cf8,#a78bfa)' },
      { name: 'Tháng 11', target: 89, color: 'linear-gradient(90deg,#34d399,#10b981)' },
      { name: 'Tháng 12', target: 96, color: 'linear-gradient(90deg,#f472b6,#fb7185)' }
    ];
    const root = document.getElementById('chart');
    const nodes = data.map(d => {
      const wrap = document.createElement('div');
      wrap.className = 'bar-group';
      wrap.innerHTML = `<div class="label-line"><span>${d.name}</span><span class="val">0%</span></div>
                        <div class="track"><div class="fill" style="background:${d.color}"></div></div>`;
      root.appendChild(wrap);
      return { ...d, valEl: wrap.querySelector('.val'), fillEl: wrap.querySelector('.fill') };
    });
    function tick(now) {
      const sec = (now || 0) / 1000;
      nodes.forEach((n, idx) => {
        const local = Math.max(0, Math.min(1, (sec - idx * 0.35) / 2.2));
        const eased = 1 - Math.pow(1 - local, 3);
        const cur = Math.round(n.target * eased);
        n.valEl.textContent = cur + '%';
        n.fillEl.style.width = (n.target * eased).toFixed(1) + '%';
      });
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  </script>
</body>
</html>)HTML";

inline constexpr const char* kTemplateLongScrollDoc = R"HTML(<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>Auto-Scroll Document</title>
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    background: #0b1120; color: #e2e8f0;
    font-family: -apple-system, BlinkMacSystemFont, sans-serif;
    padding: 28px 22px 60px; line-height: 1.6;
  }
  .hero {
    padding: 28px 22px; border-radius: 22px;
    background: linear-gradient(135deg, #1d4ed8, #7c3aed);
    margin-bottom: 24px;
  }
  .hero h1 { font-size: 26px; font-weight: 900; margin-bottom: 8px; }
  .section {
    background: #131c31; border: 1px solid #24324f;
    border-radius: 18px; padding: 20px; margin-bottom: 16px;
  }
  .section h3 { color: #38bdf8; margin-bottom: 8px; font-size: 18px; }
  .section p { color: #cbd5e1; font-size: 15px; }
</style>
</head>
<body>
  <div class="hero">
    <h1>Tài Liệu Dài Cuộn Tự Động</h1>
    <p>Mẫu kiểm thử chế độ Auto-Scroll từ đầu trang xuống cuối trang mượt mà khi xuất video.</p>
  </div>
  <div class="section"><h3>Phần 1 • Đọc Tệp HTML &amp; Gói ZIP</h3><p>Hỗ trợ chọn tệp .html đơn lẻ hoặc gói .zip chứa đầy đủ thư mục CSS, JS và hình ảnh nội bộ.</p></div>
  <div class="section"><h3>Phần 2 • Khóa Khung Hình Chuẩn</h3><p>Bộ điều khiển thời gian ảo giữ tốc độ khung hình ổn định 30/60 FPS kể cả với hiệu ứng nặng.</p></div>
  <div class="section"><h3>Phần 3 • Hỗ Trợ CDN &amp; Font Web</h3><p>Tải trực tiếp Google Fonts, Tailwind, Three.js hoặc biểu đồ trực tuyến trước khi ghi hình.</p></div>
  <div class="section"><h3>Phần 4 • Xuất H.264 MP4 Tối Ưu</h3><p>Video đầu ra tương thích ngay với Thư viện Ảnh iOS, Zalo, Telegram, CapCut và TikTok.</p></div>
  <div class="section"><h3>Phần 5 • Hoàn Tất Cuối Trang</h3><p>Chế độ cuộn mượt tự động dừng nhẹ ở đầu và cuối trang để người xem dễ theo dõi nội dung.</p></div>
</body>
</html>)HTML";

inline const HtmlTemplateItem* getBuiltInTemplates(int& outCount) noexcept {
    static const HtmlTemplateItem kItems[] = {
        {
            "Neon Cyber Intro (60 FPS)",
            "Hiệu ứng hạt Canvas + chữ chuyển động dọc 9:16",
            1080, 1920, 60, 6.0, false,
            kTemplateNeonCyber
        },
        {
            "Slide Thuyết Trình Động",
            "Thẻ nội dung trượt mượt theo từng mốc thời gian",
            1080, 1920, 30, 5.0, false,
            kTemplateSlideShow
        },
        {
            "Biểu Đồ Tăng Trưởng Động",
            "Thanh dữ liệu chạy phần trăm theo thời gian thực",
            1080, 1080, 60, 4.5, false,
            kTemplateDataChart
        },
        {
            "Trang Bài Viết Dài (Auto-Scroll)",
            "Cuộn mượt tự động từ đầu đến cuối trang HTML dài",
            1080, 1920, 30, 8.0, true,
            kTemplateLongScrollDoc
        }
    };
    outCount = static_cast<int>(sizeof(kItems) / sizeof(kItems[0]));
    return kItems;
}

} // namespace rebase::html2video
