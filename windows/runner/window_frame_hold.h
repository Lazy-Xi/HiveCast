#pragma once
#include <memory>
#include <string>

class WindowFrameHold {
 public:
  virtual ~WindowFrameHold() = default;
  virtual bool IsAlive() const = 0;
  static std::unique_ptr<WindowFrameHold> Attach(const std::string& track,
                                                  const std::string& source);
};
