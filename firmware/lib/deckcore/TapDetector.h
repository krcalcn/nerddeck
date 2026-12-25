#pragma once

#include <cstdint>

struct Tap {
  int target;  // -1 when nothing fired
  bool hold;
};

// Turns noisy touch samples into single taps and holds.
class TapDetector {
 public:
  // Takes the target under the finger, or -1. A target that can be held fires when
  // let go or after the hold time; any other fires as soon as the touch is steady.
  Tap update(int target, bool canHold, uint32_t nowMs);

 private:
  int last_ = -1;
  int same_ = 0;
  int empty_ = 0;
  bool armed_ = true;
  int held_ = -1;
  uint32_t heldSince_ = 0;
};
