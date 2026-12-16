#include "window_frame_hold.h"

#include <charconv>
#include <windows.h>

#define RTC_DESKTOP_DEVICE
#define LIB_WEBRTC_API_DLL
#include "flutter_webrtc/flutter_web_r_t_c_plugin.h"
#include "flutter_webrtc.h"

namespace {
using libwebrtc::RTCVideoFrame;
using libwebrtc::scoped_refptr;

class WindowFrames final : public WindowFrameHold,
                           public libwebrtc::RTCVideoProcessor {
 public:
  WindowFrames(HWND window, DWORD pid, const std::string& track)
      : window_(window), pid_(pid), track_(track) {}

  bool Start() {
    auto* plugin = FlutterWebRTCPluginSharedInstance();
    attached_ = plugin && plugin->AddVideoProcessor(track_, this);
    return attached_;
  }

  ~WindowFrames() override {
    // Removal synchronizes with Process before releasing the cached frame.
    if (attached_)
      FlutterWebRTCPluginSharedInstance()->RemoveVideoProcessor(track_, this);
  }

  bool IsAlive() const override {
    DWORD pid = 0;
    return GetWindowThreadProcessId(window_, &pid) && pid == pid_;
  }

  scoped_refptr<RTCVideoFrame> Process(scoped_refptr<RTCVideoFrame> frame) override {
    if (!IsAlive()) {
      last_ = nullptr;
      return nullptr;
    }
    // WebRTC may send a 1x1 placeholder during minimize/restore transitions.
    // Keep real black content when the window is rendering normally.
    if (IsIconic(window_) || frame->width() <= 1 || frame->height() <= 1)
      return last_;
    // The capture buffer can be reused immediately after this callback.
    last_ = frame->Copy();
    return frame;
  }

 private:
  HWND window_;
  DWORD pid_;
  std::string track_;
  bool attached_ = false;
  scoped_refptr<RTCVideoFrame> last_;
};
}  // namespace

std::unique_ptr<WindowFrameHold> WindowFrameHold::Attach(
    const std::string& track, const std::string& source) {
  uintptr_t id = 0;
  const auto end = source.data() + source.size();
  const auto parsed = std::from_chars(source.data(), end, id);
  if (parsed.ec != std::errc{} || parsed.ptr != end) return nullptr;
  const auto hwnd = reinterpret_cast<HWND>(id);
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (!pid || IsIconic(hwnd)) return nullptr;
  auto processor = std::make_unique<WindowFrames>(hwnd, pid, track);
  if (!processor->Start()) return nullptr;
  return processor;
}
