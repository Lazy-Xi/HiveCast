#include <algorithm>
#include <cstdint>
#include <dwmapi.h>
#include <memory>
#include <windows.h>

namespace {
struct BitmapDC {
  HDC dc;
  HBITMAP bitmap;
  HGDIOBJ previous;
  BitmapDC(HDC source, int width, int height)
      : dc(CreateCompatibleDC(source)),
        bitmap(CreateCompatibleBitmap(source, width, height)),
        previous(SelectObject(dc, bitmap)) {}
  void Deselect() {
    if (previous)
      SelectObject(dc, previous);
    previous = nullptr;
  }
  ~BitmapDC() {
    Deselect();
    if (bitmap)
      DeleteObject(bitmap);
    if (dc)
      DeleteDC(dc);
  }
};
struct DisplayDC {
  HDC dc = GetDC(nullptr);
  ~DisplayDC() {
    if (dc)
      ReleaseDC(nullptr, dc);
  }
};
} // namespace

// WebRTC also enumerates transparent overlays and background helper windows.
// Filter by window properties, never by application name or pixel content.
extern "C" __declspec(dllexport) bool HiveCastShareableWindow(int64_t id) {
  const auto hwnd = reinterpret_cast<HWND>(static_cast<intptr_t>(id));
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (!pid || pid == GetCurrentProcessId() || !IsWindowVisible(hwnd) ||
      hwnd == GetShellWindow() || GetAncestor(hwnd, GA_ROOT) != hwnd)
    return false;

  const auto ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  if (ex & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE))
    return false;
  if ((ex & WS_EX_LAYERED) && (ex & WS_EX_TRANSPARENT))
    return false;
  if (ex & WS_EX_LAYERED) {
    BYTE alpha = 0;
    DWORD flags = 0;
    COLORREF key = 0;
    if (GetLayeredWindowAttributes(hwnd, &key, &alpha, &flags) &&
        (flags & LWA_ALPHA) && alpha == 0)
      return false;
  }

  DWORD cloaked = 0;
  if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked,
                                      sizeof(cloaked))) &&
      cloaked)
    return false;
  // A minimized application has a tiny icon rectangle, not its normal size.
  RECT bounds{};
  return IsIconic(hwnd) ||
         (GetWindowRect(hwnd, &bounds) && bounds.right - bounds.left >= 32 &&
          bounds.bottom - bounds.top >= 32);
}

// Only called by a Dart worker isolate. Never substitute a desktop crop for
// an unavailable window: it could show unrelated windows in the preview.
extern "C" __declspec(dllexport) uint8_t *HiveCastPreview(int64_t id,
                                                          bool window) {
  HWND hwnd = nullptr;
  int x = 0, y = 0, width = 0, height = 0;
  if (window) {
    hwnd = reinterpret_cast<HWND>(static_cast<intptr_t>(id));
    RECT rect{};
    DWORD affinity = 0;
    if (!HiveCastShareableWindow(id) || IsIconic(hwnd) ||
        IsHungAppWindow(hwnd) || !GetWindowRect(hwnd, &rect) ||
        (GetWindowDisplayAffinity(hwnd, &affinity) && affinity != WDA_NONE))
      return nullptr;
    width = rect.right - rect.left;
    height = rect.bottom - rect.top;
  } else {
    // WebRTC's Windows screen IDs are EnumDisplayDevices indices.
    DISPLAY_DEVICEW device{};
    device.cb = sizeof(device);
    DEVMODEW mode{};
    mode.dmSize = sizeof(mode);
    if (id < 0 ||
        !EnumDisplayDevicesW(nullptr, static_cast<DWORD>(id), &device, 0) ||
        !(device.StateFlags & DISPLAY_DEVICE_ACTIVE) ||
        !EnumDisplaySettingsW(device.DeviceName, ENUM_CURRENT_SETTINGS, &mode))
      return nullptr;
    x = mode.dmPosition.x;
    y = mode.dmPosition.y;
    width = static_cast<int>(mode.dmPelsWidth);
    height = static_cast<int>(mode.dmPelsHeight);
  }
  if (width <= 0 || height <= 0 ||
      static_cast<int64_t>(width) * height > 64000000)
    return nullptr;
  DisplayDC display;
  if (!display.dc)
    return nullptr;
  HDC source = display.dc;
  std::unique_ptr<BitmapDC> full;
  if (window) {
    full = std::make_unique<BitmapDC>(display.dc, width, height);
    if (!full->previous || !PrintWindow(hwnd, full->dc, PW_RENDERFULLCONTENT))
      return nullptr;
    source = full->dc;
  }
  const double scale = std::min({480.0 / width, 270.0 / height, 1.0});
  const int w = std::max(1, static_cast<int>(width * scale));
  const int h = std::max(1, static_cast<int>(height * scale));
  BitmapDC scaled(display.dc, w, h);
  if (!scaled.previous)
    return nullptr;
  SetStretchBltMode(scaled.dc, HALFTONE);
  SetBrushOrgEx(scaled.dc, 0, 0, nullptr);
  if (!StretchBlt(scaled.dc, 0, 0, w, h, source, x, y, width, height, SRCCOPY))
    return nullptr;
  scaled.Deselect();
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = w;
  info.bmiHeader.biHeight = h;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 24;
  BITMAPFILEHEADER header{};
  header.bfType = 0x4d42;
  header.bfOffBits = sizeof(header) + sizeof(BITMAPINFOHEADER);
  header.bfSize = header.bfOffBits + ((w * 3 + 3) & ~3) * h;
  auto data = std::make_unique<uint8_t[]>(header.bfSize);
  if (GetDIBits(display.dc, scaled.bitmap, 0, h, data.get() + header.bfOffBits,
                &info, DIB_RGB_COLORS) != h)
    return nullptr;
  memcpy(data.get(), &header, sizeof(header));
  memcpy(data.get() + sizeof(header), &info.bmiHeader, sizeof(info.bmiHeader));
  return data.release();
}

extern "C" __declspec(dllexport) void HiveCastFreePreview(uint8_t *data) {
  delete[] data;
}
