#pragma once

#include <array>
#include <cstdint>

#include "Layout.h"
#include "Protocol.h"

struct Change {
  enum Kind { None, Screen, Part };
  Kind kind;
  ::Part part;
  int index;
};

// Tracks what the Mac has sent and when to ask for it again.
class Session {
 public:
  Change apply(const HostMsg& message, uint32_t nowMs);

  // True once, at the moment the Mac has been silent for too long.
  bool expire(uint32_t nowMs);

  // True when a hello should be sent now.
  bool takeHello(uint32_t nowMs);

  bool online() const { return online_; }
  const Screen& screen() const { return screen_; }
  const Icon& icon(int button) const { return icons_[button]; }

 private:
  Screen screen_;
  std::array<Icon, kButtonCount> icons_;
  int received_ = 0;
  uint32_t heardAt_ = 0;
  uint32_t helloAt_ = 0;
  bool online_ = false;
  bool saidHello_ = false;
  bool repair_ = false;
};
