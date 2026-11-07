#!/usr/bin/env python3
"""
Facebook Auto-Poster & Token Diagnostic CLI
Supports:
1. Diagnostic Verification of Page Access Token vs User Access Token (--verify)
2. Interactive Graph API Explorer direct launcher (--open-explorer)
3. Exchange Short-Lived Token to Never-Expiring Long-Lived Page Token (--exchange-token)
4. Test Feed Post (--post-test)
5. Video & Reels Upload to Facebook Page (python3 fb_post.py <video_path> <caption> [--no-confirm])
"""

import sys
import os
import json
import argparse
import subprocess
from pathlib import Path

try:
    import requests
except ImportError:
    print("❌ Thư viện 'requests' chưa được cài đặt. Vui lòng chạy: pip install requests")
    sys.exit(1)

CONFIG_PATH = Path(__file__).resolve().parent / "fb_token.json"
GRAPH_API_VERSION = "v20.0"
GRAPH_BASE_URL = f"https://graph.facebook.com/{GRAPH_API_VERSION}"


def load_config() -> dict:
    if not CONFIG_PATH.exists():
        default_config = {
            "app_id": "1691381409171844",
            "page_id": "1439141035943463",
            "page_name": "TeachTech",
            "access_token": "",
            "app_secret": ""
        }
        with open(CONFIG_PATH, "w", encoding="utf-8") as f:
            json.dump(default_config, f, indent=2, ensure_ascii=False)
        return default_config

    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def save_config(cfg: dict) -> None:
    with open(CONFIG_PATH, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2, ensure_ascii=False)


def open_graph_explorer(app_id: str) -> None:
    url = f"https://developers.facebook.com/tools/explorer/?app_id={app_id}"
    print(f"\n🌐 Đang mở Facebook Graph API Explorer trên trình duyệt mặc định ...")
    print(f"👉 URL: {url}\n")
    subprocess.run(["open", url], check=False)


def verify_token(token: str, expected_page_id: str) -> bool:
    print("\n🔍 [1/2] KIỂM TRA ĐỊNH DANH TOKEN QUA GRAPH API...")
    url = f"{GRAPH_BASE_URL}/me"
    params = {
        "fields": "id,name,category",
        "access_token": token
    }
    
    try:
        res = requests.get(url, params=params, timeout=15)
        data = res.json()
    except Exception as e:
        print(f"❌ Lỗi kết nối mạng tới Facebook Graph API: {e}")
        return False

    if "error" in data:
        err = data["error"]
        print(f"❌ Token không hợp lệ hoặc đã hết hạn!")
        print(f"  • Mã lỗi: {err.get('code')}")
        print(f"  • Phân loại: {err.get('type')}")
        print(f"  • Thông báo: {err.get('message')}")
        return False

    target_id = str(data.get("id"))
    target_name = data.get("name", "N/A")
    category = data.get("category")

    print(f"  • ID đối tượng: {target_id}")
    print(f"  • Tên đối tượng: {target_name}")
    if category:
        print(f"  • Chuyên mục: {category}")

    if target_id == expected_page_id:
        print(f"\n✅ CHUẨN XÁC 100%! Đây là PAGE ACCESS TOKEN của Fanpage '{target_name}' (ID: {target_id}).")
        print("✅ Bạn đã có đầy đủ quyền đăng bài (Feed) và tải video lên Fanpage này.")
        return True
    else:
        print(f"\n⚠️ CẢNH BÁO LỖI: ĐÂY LÀ USER TOKEN (HOẶC TOKEN CỦA PAGE KHÁC)!")
        print(f"  • ID hiện tại của Token: {target_id} ('{target_name}')")
        print(f"  • ID Fanpage mục tiêu:    {expected_page_id}")
        print("\n👉 NGUYÊN NHÂN LỖI #200:")
        print("   Khi gọi API post lên Page bằng User Token, Facebook Graph API sẽ chặn ngay với lỗi:")
        print("   '(#200) If posting to a page, requires both pages_read_engagement and pages_manage_posts permission with page token'")
        print("   (Lưu ý 4 chữ cuối: 'WITH PAGE TOKEN' - Facebook bắt buộc dùng Token của chính Page!)")
        print("\n💡 CÁCH SỬA TRONG 30 GIÂY:")
        print("   1. Mở Graph API Explorer:")
        print(f"      https://developers.facebook.com/tools/explorer/?app_id=1691381409171844")
        print("   2. Tại mục 'Permissions', đảm bảo đã add 3 quyền:")
        print("      - pages_show_list")
        print("      - pages_read_engagement")
        print("      - pages_manage_posts")
        print("   3. Bấm nút xanh 'Generate Access Token' -> Đồng ý cấp quyền cho Page TeachTech.")
        print("   4. ⚡ BƯỚC QUYẾT ĐỊNH: Tại ô dropdown 'User or Page' (ngay dưới ô Meta App),")
        print("      CHUYỂN từ 'User Token' sang chọn PAGE 'TeachTech'!")
        print("   5. Copy chuỗi Access Token mới xuất hiện dán vào fb_token.json.")
        return False


def post_feed_test(token: str, page_id: str, message: str = "Test post from TeachTech Publisher Script") -> bool:
    print(f"\n📤 [2/2] ĐANG THỬ ĐĂNG BÀI TEST LÊN PAGE {page_id}...")
    url = f"{GRAPH_BASE_URL}/{page_id}/feed"
    payload = {
        "message": message,
        "access_token": token
    }

    res = requests.post(url, data=payload, timeout=20)
    data = res.json()

    if "error" in data:
        err = data["error"]
        print(f"❌ Đăng bài thất bại:")
        print(f"  • Mã lỗi: {err.get('code')}")
        print(f"  • Thông báo: {err.get('message')}")
        return False

    post_id = data.get("id")
    print(f"🎉 ĐĂNG BÀI THÀNH CÔNG!")
    print(f"  • Post ID: {post_id}")
    print(f"  • Link bài viết: https://facebook.com/{post_id}")
    return True


def upload_video_to_page(
    token: str,
    page_id: str,
    video_path: str,
    caption: str,
    title: str = None
) -> bool:
    v_path = Path(video_path).resolve()
    if not v_path.exists():
        print(f"❌ Không tìm thấy tệp video tại: {v_path}")
        return False

    file_size_mb = v_path.stat().st_size / (1024 * 1024)
    print(f"\n🎬 ĐANG TẢI VIDEO LÊN FANPAGE {page_id}...")
    print(f"  • Tệp: {v_path.name} ({file_size_mb:.2f} MB)")
    print(f"  • Caption: {caption[:80]}..." if len(caption) > 80 else f"  • Caption: {caption}")

    url = f"{GRAPH_BASE_URL}/{page_id}/videos"
    data = {
        "access_token": token,
        "description": caption,
    }
    if title:
        data["title"] = title

    with open(v_path, "rb") as video_file:
        files = {
            "source": (v_path.name, video_file, "video/mp4")
        }
        print("⏳ Đang upload dữ liệu video lên máy chủ Meta (có thể mất 10-30s)...")
        res = requests.post(url, data=data, files=files, timeout=300)

    res_data = res.json()
    if "error" in res_data:
        err = res_data["error"]
        print(f"❌ Tải video thất bại:")
        print(f"  • Mã lỗi: {err.get('code')}")
        print(f"  • Thông báo: {err.get('message')}")
        return False

    video_id = res_data.get("id")
    print(f"\n🎉 XUẤT BẢN VIDEO THÀNH CÔNG LÊN FANPAGE!")
    print(f"  • Video ID: {video_id}")
    print(f"  • Xem video: https://facebook.com/{video_id}")
    return True


def exchange_to_permanent_page_token(
    user_token: str,
    app_id: str,
    app_secret: str,
    page_id: str
) -> str | None:
    print("\n🔄 ĐANG CHUYỂN ĐỔI TOKEN SANG LONG-LIVED & VĨNH VIỄN...")
    
    # Bước 1: Đổi Short-Lived User Token thành Long-Lived User Token (60 ngày)
    exchange_url = f"{GRAPH_BASE_URL}/oauth/access_token"
    params = {
        "grant_type": "fb_exchange_token",
        "client_id": app_id,
        "client_secret": app_secret,
        "fb_exchange_token": user_token
    }
    
    res1 = requests.get(exchange_url, params=params, timeout=15)
    data1 = res1.json()
    if "error" in data1:
        print(f"❌ Không thể tạo Long-Lived User Token: {data1['error'].get('message')}")
        return None

    long_lived_user_token = data1.get("access_token")
    print("  ✅ [1/2] Đã sinh Long-Lived User Token (hạn 60 ngày).")

    # Bước 2: Lấy Page Access Token từ Long-Lived User Token -> Token này NEVER EXPIRE (Vĩnh viễn)
    page_token_url = f"{GRAPH_BASE_URL}/{page_id}"
    params2 = {
        "fields": "access_token,name",
        "access_token": long_lived_user_token
    }
    res2 = requests.get(page_token_url, params2, timeout=15)
    data2 = res2.json()

    if "error" in data2:
        print(f"❌ Không thể lấy Page Access Token: {data2['error'].get('message')}")
        return None

    permanent_page_token = data2.get("access_token")
    page_name = data2.get("name", "Fanpage")
    print(f"  ✅ [2/2] ĐÃ TẠO THÀNH CÔNG PERMANENT PAGE ACCESS TOKEN (VĨNH VIỄN) CHO '{page_name}'!")
    
    return permanent_page_token


def main():
    parser = argparse.ArgumentParser(description="Facebook Auto-Publisher & Token Diagnostic")
    parser.add_argument("video_path", nargs="?", help="Đường dẫn file video MP4 cần tải lên")
    parser.add_argument("caption", nargs="?", help="Nội dung caption bài viết/video")
    parser.add_argument("--no-confirm", action="store_true", help="Tự động đăng không cần hỏi lại")
    parser.add_argument("--verify", action="store_true", help="Kiểm tra hợp lệ và phân loại của Access Token")
    parser.add_argument("--post-test", action="store_true", help="Đăng thử 1 status text lên Fanpage")
    parser.add_argument("--open-explorer", action="store_true", help="Mở Graph API Explorer trên Chrome")
    parser.add_argument("--exchange-token", help="User Access Token cần đổi sang Permanent Page Token")
    parser.add_argument("--app-secret", help="App Secret của Meta App (nếu chưa lưu trong config)")

    args = parser.parse_args()
    cfg = load_config()

    if args.open_explorer:
        open_graph_explorer(cfg.get("app_id", "1691381409171844"))
        return

    if args.exchange_token:
        app_secret = args.app_secret or cfg.get("app_secret")
        if not app_secret:
            print("❌ Cần cung cấp App Secret để đổi token. Chạy:")
            print(f"   python3 fb_post.py --exchange-token <USER_TOKEN> --app-secret <YOUR_APP_SECRET>")
            return
        
        perm_token = exchange_to_permanent_page_token(
            user_token=args.exchange_token,
            app_id=cfg["app_id"],
            app_secret=app_secret,
            page_id=cfg["page_id"]
        )
        if perm_token:
            cfg["access_token"] = perm_token
            cfg["app_secret"] = app_secret
            save_config(cfg)
            print("💾 Đã tự động cập nhật Permanent Token vào file fb_token.json!")
            print("🎉 Bạn đã sẵn sàng xuất bản video tự động bất kỳ lúc nào!")
        return

    token = cfg.get("access_token", "").strip()
    page_id = cfg.get("page_id", "1439141035943463").strip()

    if not token:
        print("\n⚠️ Chưa có access_token trong fb_token.json!")
        print("💡 Hãy lấy Page Access Token từ Graph API Explorer:")
        print(f"   python3 fb_post.py --open-explorer")
        print("   Sau đó dán token vào fb_token.json và chạy lại.")
        return

    if args.verify:
        verify_token(token, page_id)
        return

    if args.post_test:
        if verify_token(token, page_id):
            post_feed_test(token, page_id)
        return

    # Upload video
    if args.video_path and args.caption:
        if not args.no_confirm:
            ans = input(f"❓ Xác nhận đăng video '{args.video_path}' lên Fanpage '{cfg.get('page_name')}'? (y/N): ")
            if ans.lower() != "y":
                print("Đã hủy.")
                return

        upload_video_to_page(
            token=token,
            page_id=page_id,
            video_path=args.video_path,
            caption=args.caption
        )
    else:
        # Mặc định chạy verify nếu không có arguments
        verify_token(token, page_id)


if __name__ == "__main__":
    main()
