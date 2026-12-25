#include "Session.h"

namespace {
constexpr uint32_t kSilenceMs = 6000;
constexpr uint32_t kHelloMs = 2000;
}

Change Session::apply(const HostMsg& message, uint32_t nowMs) {
  const Change nothing = {Change::None, Part::Clock, -1};
  if (message.type == MsgType::Invalid) return nothing;
  heardAt_ = nowMs;

  if (message.type == MsgType::Screen) {
    screen_ = message.screen;
    for (auto& icon : icons_) icon = {};
    received_ = 1;
    online_ = true;
    repair_ = false;
    return {Change::Screen, Part::Clock, -1};
  }
  if (!online_) return nothing;

  if (message.type == MsgType::Ping) {
    if (message.rev != screen_.rev || message.count != received_) repair_ = true;
    return nothing;
  }
  const bool isIcon = message.type == MsgType::Icon;
  if ((!isIcon && message.type != MsgType::Part) || message.rev != screen_.rev) return nothing;

  const Part part = isIcon ? Part::Button : message.part;
  if (part == Part::Button && message.index >= static_cast<int>(screen_.buttons.size())) return nothing;
  if (isIcon) {
    icons_[message.index] = message.icon;
  } else {
    switch (part) {
      case Part::Clock: screen_.clock = message.screen.clock; break;
      case Part::Claude: screen_.claude = message.screen.claude; break;
      case Part::Meeting: screen_.meeting = message.screen.meeting; break;
      case Part::Song: screen_.song = message.screen.song; break;
      case Part::Button: screen_.buttons[message.index] = message.button; break;
    }
  }
  received_++;
  return {Change::Part, part, message.index};
}

bool Session::expire(uint32_t nowMs) {
  if (!online_ || nowMs - heardAt_ < kSilenceMs) return false;
  online_ = false;
  return true;
}

bool Session::takeHello(uint32_t nowMs) {
  bool offlineTurn = !online_ && (!saidHello_ || nowMs - helloAt_ >= kHelloMs);
  if (!offlineTurn && !(online_ && repair_)) return false;
  repair_ = false;
  saidHello_ = true;
  helloAt_ = nowMs;
  return true;
}
