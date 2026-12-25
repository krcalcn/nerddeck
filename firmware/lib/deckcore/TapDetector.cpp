#include "TapDetector.h"

namespace {
constexpr int kSamplesToFire = 3;
constexpr int kSamplesToRearm = 5;
constexpr uint32_t kHoldMs = 600;
constexpr Tap kNothing = {-1, false};
}

Tap TapDetector::update(int target, bool canHold, uint32_t nowMs) {
  if (target < 0) {
    same_ = 0;
    last_ = -1;
    if (++empty_ < kSamplesToRearm) return kNothing;
    armed_ = true;
    int released = held_;
    held_ = -1;
    return {released, false};
  }
  empty_ = 0;
  same_ = target == last_ ? same_ + 1 : 1;
  last_ = target;

  if (held_ >= 0) {
    if (target != held_) {
      if (same_ >= kSamplesToFire) held_ = -1;
      return kNothing;
    }
    if (nowMs - heldSince_ < kHoldMs) return kNothing;
    held_ = -1;
    return {target, true};
  }

  if (!armed_ || same_ < kSamplesToFire) return kNothing;
  armed_ = false;
  if (!canHold) return {target, false};
  held_ = target;
  heldSince_ = nowMs;
  return kNothing;
}
