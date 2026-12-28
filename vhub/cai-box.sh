#!/bin/bash
# vhub — cài / nâng cấp box (Armbian, Debian 11/12 arm64) bằng MỘT lệnh:
#
#   curl -fsSL https://raw.githubusercontent.com/quannh/quannh/main/vhub/cai-box.sh | sudo bash
#
# Box ở chi nhánh khác (nối qua Internet bằng Tailscale):
#
#   curl -fsSL https://raw.githubusercontent.com/quannh/quannh/main/vhub/cai-box.sh | sudo bash -s -- --tailscale-authkey <khóa>
#
# Box chạy bằng Docker (cups, airsaned, vhubd trong container — Q15): box mới có Docker Compose, box đã chuyển (có
# /opt/stacks/vhub/compose.yaml) tự chọn; box đang cài thẳng lên Debian giữ nguyên kiểu đó tới khi thêm
# `-s -- --docker` sau `sudo bash`. Chỉ bản Docker có đủ driver cho mọi loại máy in (docs/MA-TRAN-MAY-IN.md).
#
# Script này chỉ tải gói cài đúng phiên bản bên dưới từ GitHub Releases, KIỂM SHA-256 ghim sẵn
# (gói bị tráo ⇒ dừng, không cài), giải nén rồi chạy vhub-box.sh hoặc vhub-box-docker.sh (ảnh Docker kiểm theo
# SHA-256 ghim trong ANH-DOCKER.txt của chính gói này; cài lại nhiều lần vẫn an toàn).
# Tệp này do scripts/phat-hanh.sh của repo mã nguồn sinh ra — đừng sửa tay.

vhub_cai_box() {
  set -euo pipefail
  # SSH rớt (SIGHUP) không được giết bash này: bash không tương tác vẫn chạy bẫy EXIT khi nhận
  # SIGHUP ⇒ xóa thư mục gói trong khi vhub-box.sh (bỏ qua SIGHUP) còn đang cài từ đó.
  # Lệnh con kế thừa, nên vhub-box.sh cũng bỏ qua ngay từ đầu.
  trap '' HUP
  local ver="2.5.1"
  local url="https://github.com/quannh/quannh/releases/download/vhub-2.5.1/vhub-box-arm64-2.5.1.tar.gz"
  local sha="bc6f7b79c16ca053187812c6a7322b0830f7b44b94f15f0d01dabf97c716901b"

  if [ "$(id -u)" != 0 ]; then
    echo "[LỖI] Cần quyền root — chạy: curl -fsSL … | sudo bash" >&2
    return 1
  fi
  case "$(uname -m)" in
    aarch64|arm64) ;;
    *) echo "[LỖI] Gói này cho box arm64 (máy này: $(uname -m))" >&2; return 1 ;;
  esac
  command -v curl >/dev/null || { echo "[LỖI] Thiếu curl: apt-get install -y curl" >&2; return 1; }

  local tmp
  tmp="$(mktemp -d /tmp/vhub-box.XXXXXX)"
  # Ghi SẴN đường dẫn vào lệnh dọn: trap EXIT chạy sau khi hàm đã thoát ⇒ biến cục bộ `tmp` không còn,
  # với `set -u` lệnh dọn báo «tmp: unbound variable», thoát mã 1 và bỏ lại thư mục tạm (đo 07/11/2026).
  trap "rm -rf -- '$tmp'" EXIT

  echo "[vhub] tải gói cài box $ver …"
  # Giới hạn giờ: mạng chập/DNS treo không làm lệnh cài đứng mãi (gói ~8 MB, mạng chậm vẫn kịp 15 phút).
  curl -fsSL --connect-timeout 15 --max-time 900 --retry 3 --retry-delay 2 -o "$tmp/goi.tar.gz" "$url"
  if ! printf '%s  %s\n' "$sha" "$tmp/goi.tar.gz" | sha256sum -c - >/dev/null 2>&1; then
    echo "[LỖI] Gói tải về KHÔNG khớp SHA-256 ghim sẵn — dừng, không cài gì." >&2
    return 1
  fi
  echo "[vhub] gói khớp SHA-256 — giải nén và cài"
  tar xzf "$tmp/goi.tar.gz" -C "$tmp" --no-same-owner --no-same-permissions
  chown -R root:root "$tmp"
  chmod -R u+rwX,go+rX,go-w "$tmp"
  chmod 0755 "$tmp/vhub-box.sh" "$tmp/vhub-box-docker.sh" "$tmp/vhub-box-quay-lai.sh" "$tmp"/*-arm64

  # --docker chỉ dành cho script này (chọn bộ cài), không chuyển tiếp.
  local script=vhub-box.sh a args=()
  for a in "$@"; do
    case "$a" in
      --docker) script=vhub-box-docker.sh ;;
      *) args+=("$a") ;;
    esac
  done
  if [ -f /opt/stacks/vhub/compose.yaml ] || { [ ! -x /usr/local/bin/vhubd ] && docker compose version >/dev/null 2>&1; }; then
    script=vhub-box-docker.sh
  fi
  echo "[vhub] chạy $script"
  # </dev/null: script đang được bash đọc từ đường ống `curl | bash` — chương trình con đọc stdin
  # sẽ «nuốt» phần còn lại của script. vhub-box.sh không hỏi gì khi không có bàn phím.
  "$tmp/$script" "${args[@]}" </dev/null
}

# Gọi ở dòng CUỐI: bash phải đọc hết tệp trước khi chạy (tải dở giữa chừng ⇒ không chạy nửa script).
vhub_cai_box "$@"
