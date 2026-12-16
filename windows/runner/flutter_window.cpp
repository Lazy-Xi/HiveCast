#include "flutter_window.h"

#include <optional>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  // Configure the compositor before starting Flutter: Dart's window manager
  // attaches after the first frame and must never expose a native frame first.
  const DWMNCRENDERINGPOLICY policy = DWMNCRP_USEWINDOWSTYLE;
  DwmSetWindowAttribute(GetHandle(), DWMWA_NCRENDERING_POLICY, &policy,
                        sizeof(policy));
  const int corner_preference = 2;  // DWMWCP_ROUND (Windows 11).
  DwmSetWindowAttribute(GetHandle(), 33, &corner_preference, sizeof(corner_preference));
  RECT frame = GetClientArea();
  RECT bounds{};
  GetWindowRect(GetHandle(), &bounds);
  bootstrap_client_fills_window_ =
      frame.right - frame.left == bounds.right - bounds.left &&
      frame.bottom - frame.top == bounds.bottom - bounds.top;

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  window_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "hivecast/window",
      &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "windowFrameHold") {
          const auto& args = std::get<flutter::EncodableList>(*call.arguments());
          const auto& track = std::get<std::string>(args.at(0));
          frame_holds_.erase(track);
          if (args.size() > 1) {
            auto hold = WindowFrameHold::Attach(track, std::get<std::string>(args.at(1)));
            if (!hold) {
              result->Success(flutter::EncodableValue(false));
              return;
            }
            frame_holds_[track] = std::move(hold);
          }
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "isSharedWindowAlive") {
          const auto it = frame_holds_.find(std::get<std::string>(*call.arguments()));
          result->Success(flutter::EncodableValue(
              it != frame_holds_.end() && it->second->IsAlive()));
        } else if (call.method_name() == "getHandle") {
          result->Success(flutter::EncodableValue(
              reinterpret_cast<int64_t>(GetHandle())));
        } else if (call.method_name() == "getBootstrapClientFillsWindow") {
          result->Success(flutter::EncodableValue(bootstrap_client_fills_window_));
        } else if (call.method_name() == "getSystemWindowState") {
          RECT region{};
          const bool custom_region = GetWindowRgnBox(GetHandle(), &region) != ERROR;
          BOOL rendering = FALSE;
          DwmGetWindowAttribute(GetHandle(), DWMWA_NCRENDERING_ENABLED,
                                &rendering, sizeof(rendering));
          result->Success(flutter::EncodableValue(flutter::EncodableMap{
            {flutter::EncodableValue("customRegion"), flutter::EncodableValue(custom_region)},
            {flutter::EncodableValue("compositorFrame"), flutter::EncodableValue(rendering != FALSE)},
          }));
        } else {
          result->NotImplemented();
        }
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  frame_holds_.clear();
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    // This also runs during CreateWindow, before the Flutter controller or
    // Dart window-manager subclass exists. Keep WS_OVERLAPPEDWINDOW for native
    // resize/snap/maximize behavior, but give all its pixels to our own UI.
    // Once attached, window_manager handles these messages before this fallback.
    case WM_NCCALCSIZE: {
      auto* proposed = wparam
          ? &reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam)->rgrc[0]
          : reinterpret_cast<RECT*>(lparam);
      if (IsZoomed(hwnd)) {
        MONITORINFO monitor{};
        monitor.cbSize = sizeof(monitor);
        if (GetMonitorInfo(MonitorFromRect(proposed, MONITOR_DEFAULTTONEAREST),
                           &monitor)) {
          *proposed = monitor.rcWork;
        }
      }
      return 0;
    }
    case 0x00AE:  // WM_NCUAHDRAWCAPTION
    case 0x00AF:  // WM_NCUAHDRAWFRAME
      return 0;
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      const UINT dpi = GetDpiForWindow(hwnd);
      info->ptMinTrackSize.x = MulDiv(760, dpi, 96);
      info->ptMinTrackSize.y = MulDiv(520, dpi, 96);
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
